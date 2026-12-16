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

  # Reject empty or directory traversal segments
  if [[ -z "$prefix" || -z "$suffix" || "$vol" == *"/"* || "$vol" == *".."* ]]; then
    echo "[error] invalid external volume name '$vol'" >&2
    exit 1
  fi

  # Require volume prefix to match a service in compose.yaml or the compose project name
  if [[ "$prefix" != "$PROJECT" ]] && ! jq -e --arg svc "$prefix" '.services | has($svc)' <<<"$COMPOSE_JSON" >/dev/null; then
    echo "[error] volume '$vol' prefix '$prefix' does not match project '$PROJECT' or any service in compose.yaml" >&2
    exit 1
  fi

  # Build the path on host
  if [[ "$prefix" == "$PROJECT" ]]; then
    target="${BASE_DIR}/${PROJECT}/${suffix}"
  else
    # Strip project prefix from service name if necessary
    svc_dir="${prefix#"${PROJECT}-"}"
    svc_dir="${svc_dir#"${PROJECT}_"}"
    target="${BASE_DIR}/${PROJECT}/${svc_dir}/${suffix}"
  fi

  # Create host directory
  if [[ ! -d "$target" ]]; then
    echo "[prep] creating host dir: $target"
    mkdir -p "$target"
  fi

  # Create named bind volume (idempotent)
  if ! docker volume inspect "$vol" >/dev/null 2>&1; then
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