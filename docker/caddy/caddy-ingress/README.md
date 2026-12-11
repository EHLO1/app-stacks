## Caddy Ingress
This stack is intended to be used with a caddy-certs stack managing certificates. The caddy-certs stack handles certificate requests, renewals, and vaulting certificates in an S3 object store. This stack (caddy-ingress) can then connect to the S3 object store to pull certificates dynamically.

This stack is intended to be used as the primary ingress point to a docker host. Routes are built dynamically based on docker labels. The Caddyfile is intentionally minimal. See the caddy-docker-proxy reference below for more information.

Includes the following Caddy modules/plugins:
1. caddy-docker-proxy (https://github.com/lucaslorentz/caddy-docker-proxy)
   - Watches the docker socker (read only) for specific docker labels
   - Builds routes dynamically based on docker labels
2. caddycertkeeper (https://github.com/AndrianBdn/caddycertkeeper)
   - Used to fetch vaulted certificates from S3
   - Uses read-only S3 Access Key / Secret Key
3. caddy-l4 (https://github.com/mholt/caddy-l4)
   - Layer 4 app for Caddy
   - Allows routing raw TCP/UDP connections