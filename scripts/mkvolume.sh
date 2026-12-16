#!/usr/bin/env bash

# ==============================================================================
# Volume Creation Helper for Docker Compose & Komodo (Pre-Deploy)
# ==============================================================================
# Purpose:
#   Parses external volumes in compose.yaml (via `docker compose config --no-interpolate`)
#   and creates their host directories under /srv/docker and corresponding
#   Docker `local` (`o: bind`) volumes, if they don't already exist. Existing directories and
#   files (like from a restored backup) are not modified or overwritten.
#
# Naming & Path Requirements:
#   External volumes must use `<prefix>.<suffix>`, where `<prefix>` matches either
#   the Compose project name or a service defined in compose.yaml:
#     - <project>.<suffix>            -> /srv/docker/<project>/<suffix>
#     - <project>-<service>.<suffix>  -> /srv/docker/<project>/<service>/<suffix>
#     - <service>.<suffix>            -> /srv/docker/<project>/<service>/<suffix>
#
# Other Requirements:
#   - Must be run as root, with sudo, or with a member of the "docker" group
#   - bash, docker (compose plugin), jq
#   - Must be run from the stack's compose.yaml directory
#
# WARNING:
#   This script uses docker bind mounted named volumes! Any volumes created with this script
#   won't be removed with `docker compose down -v` and will need to be manually removed instead.
#
# Usage:
#   If this repo is already cloned locally (Like for Komodo Pre Deploy):
#     bash ../scripts/mkvolume.sh
#
#   Pull from this repo and run:
#     curl -fsSL https://raw.githubusercontent.com/EHLO1/app-stacks/main/scripts/mkvolume.sh | bash
# ==============================================================================

set -euo pipefail

BASE_DIR="/srv/docker"

COMPOSE_JSON=$(docker compose config --no-interpolate --format json)
PROJECT=$(jq -r '.name' <<<"$COMPOSE_JSON")

if [[ -z "$PROJECT" || "$PROJECT" == "null" ]]; then
  echo "[error] could not determine Compose project name" >&2
  exit 1
fi

while IFS= read -r vol; do
  [[ -z "$vol" ]] && continue

  # Require "<prefix>.<suffix>" format
  if [[ "$vol" != *.* ]]; then
    echo "[error] external volume '$vol' must follow '<service>.<name>' format" >&2
    exit 1
  fi

  prefix="${vol%%.*}"
  suffix="${vol#*.}"

  # Reject empty or directory-traversal segments
  if [[ -z "$prefix" || -z "$suffix" || "$vol" == *"/"* || "$vol" == *".."* ]]; then
    echo "[error] invalid external volume name '$vol'" >&2
    exit 1
  fi

  # Prefix should match a service in compose.yaml or the project name
  if [[ "$prefix" != "$PROJECT" ]] && ! jq -e --arg svc "$prefix" '.services | has($svc)' <<<"$COMPOSE_JSON" >/dev/null; then
    echo "[error] volume '$vol' prefix '$prefix' does not match project '$PROJECT' or any service in compose.yaml" >&2
    exit 1
  fi

  # Build the path on host
  if [[ "$prefix" == "$PROJECT" ]]; then
    target="${BASE_DIR}/${PROJECT}/${suffix}"
  else
    svc_dir="${prefix#"${PROJECT}-"}"
    svc_dir="${svc_dir#"${PROJECT}_"}"
    target="${BASE_DIR}/${PROJECT}/${svc_dir}/${suffix}"
  fi

  # Create host directory (idempotent)
  if [[ ! -d "$target" ]]; then
    echo "[prep] creating host dir: $target"
    mkdir -p "$target"
  fi

  # Create or verify named bind volume
  if docker volume inspect "$vol" >/dev/null 2>&1; then
    actual_device=$(docker volume inspect --format '{{if .Options}}{{index .Options "device"}}{{end}}' "$vol")

    if [[ -z "$actual_device" ]]; then
      mountpoint=$(docker volume inspect --format '{{.Mountpoint}}' "$vol")
      cat >&2 <<EOF
[error] volume '$vol' already exists as a standard Docker named volume.
  Current:  $mountpoint
  Expected: $target
  Options to Fix:
    1. Migrate existing data: stop the stack, copy '$mountpoint/.' to '$target', run 'docker volume rm $vol', then redeploy.
    2. Remove old volume if it's not needed: stop the stack, run 'docker volume rm $vol', then redeploy.
EOF
      exit 1
    elif [[ "$actual_device" != "$target" ]]; then
      cat >&2 <<EOF
[error] volume '$vol' device path drift detected.
  Current:  $actual_device
  Expected: $target
  Options to Fix:
    1. Pick a new path: stop the stack, move data from '$actual_device' to '$target', run 'docker volume rm $vol', then redeploy.
    2. Keep the current path: update BASE_DIR or the volume name in compose.yaml to match '$actual_device'.
EOF
      exit 1
    fi
  else
    echo "[prep] creating volume: $vol -> $target"
    docker volume create \
      --driver local \
      --opt type=none \
      --opt o=bind \
      --opt "device=${target}" \
      "$vol" >/dev/null
  fi
done < <(
  jq -r '
    (.volumes // {}) | to_entries[] |
    select(.value.external == true) |
    (.value.name // .key)
  ' <<<"$COMPOSE_JSON"
)