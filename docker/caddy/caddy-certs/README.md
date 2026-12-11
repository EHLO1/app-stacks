## Caddy Certs
The caddy-certs stack handles certificate requests, renewals, and vaulting certificates in an S3 object store. This allows stacks like the caddy-ingress stack to connect to the S3 object store to pull certificates dynamically, from a central point.

Includes the following Caddy modules/plugins:
1. caddy-dns/cloudflare
   - Used for DNS-01 validation using a Cloudflare API Token
2. caddycertkeeper
   - Used to vault issued certificates in S3