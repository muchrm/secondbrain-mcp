# syntax=docker/dockerfile:1
# BuildKit fetches only the archive selected by TARGETARCH.
ARG TARGETARCH
FROM scratch AS archive-arm64
ADD --checksum=sha256:a7061c19c760885d44add6095a389c03a4922008d736f27dcde02be0179e671a https://github.com/lstpsche/obsidian-mcp/releases/download/v6.0.1/obsidian-mcp-6.0.1-aarch64-unknown-linux-gnu.tar.gz /release.tar.gz
FROM scratch AS archive-amd64
ADD --checksum=sha256:daf7beaa1d1c16d5fa16237b7c9b0bd9b206709cffd1fe98d825e72122c3d097 https://github.com/lstpsche/obsidian-mcp/releases/download/v6.0.1/obsidian-mcp-6.0.1-x86_64-unknown-linux-gnu.tar.gz /release.tar.gz
FROM archive-${TARGETARCH} AS selected

# The upstream 6.0.1 binary needs recent glibc. Keep the tested Debian base.
FROM debian:sid-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libssl3t64 libstdc++6 \
    && rm -rf /var/lib/apt/lists/*
ENV SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt
RUN --mount=type=bind,from=selected,source=/release.tar.gz,target=/tmp/release.tar.gz \
    tar -xzf /tmp/release.tar.gz -C /usr/local/bin --no-same-owner obsidian-mcp \
    && chmod 0755 /usr/local/bin/obsidian-mcp \
    && test -s "$SSL_CERT_FILE" \
    && obsidian-mcp --version | grep -F 'obsidian-mcp 6.0.1'
RUN install -d -m 0700 -o 65534 -g 65534 /state \
    && mkdir -p /vault/.obsidian-mcp /vault/wiki/projects /vault/inbox \
    && touch /vault/index.md
USER 65534:65534
CMD ["obsidian-mcp", "--version"]
