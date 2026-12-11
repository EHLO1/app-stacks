FROM caddy:builder AS builder

RUN xcaddy build \
    --with github.com/caddy-dns/cloudflare \
    --with github.com/mholt/caddy-l4 \
    --with github.com/lucaslorentz/caddy-docker-proxy/v2 \
    --with github.com/AndrianBdn/caddycertkeeper

FROM caddy:latest

COPY --from=builder /usr/bin/caddy /usr/bin/caddy