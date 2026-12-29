#!/bin/bash
set -euo pipefail
umask 077
die(){ echo "$*" >&2; exit 1; }
cd "$(dirname "$0")/.."
base="$HOME/.local/share/secondbrain-mcp/proxy-backups"
mkdir -p "$base"
docker compose exec -T brain-mcp obsidian-mcp access doctor --access-file /state/access.json --token-file /state/brain.token --path index.md
set -- $(docker ps -q --filter label=com.docker.compose.service=mcp-proxy)
[[ $# == 1 ]] || die 'Expected exactly one running mcp-proxy'
proxy=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$1")
project=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$1")
[[ "$proxy" = /* && -d "$proxy" && -n "$project" ]] || die 'Proxy working directory not found'
token=$(docker compose exec -T brain-mcp cat /state/brain.token)
[[ "$token" =~ ^[a-zA-Z0-9._=-]+$ && ${#token} -ge 32 ]] || die 'Unexpected credential format'
cd "$proxy"
unset BRAIN_MCP_TOKEN
for f in routes.yaml .env compose.yaml; do [[ -f "$f" && ! -L "$f" ]] || die "Missing or linked $f"; done
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
 git check-ignore -q .env || die 'Proxy .env is tracked or not ignored. Stopping.'
fi
grep -q '^routes:[[:space:]]*$' routes.yaml || die 'Check routes.yaml layout'
if grep -Eq '^[[:space:]]*brain:' routes.yaml || grep -q '^BRAIN_MCP_TOKEN=' .env; then die 'Existing brain configuration left untouched'; fi
dc(){ docker compose -p "$project" "$@"; }
dc config --quiet
backup=$(mktemp -d "$base/proxy-backup.XXXXXXXX")
cp .env routes.yaml "$backup/"
echo "Private rollback folder: $backup"
rollback(){
 trap - EXIT
 cat "$backup/.env" >.env
 cat "$backup/routes.yaml" >routes.yaml
 dc up -d --no-build --no-deps --force-recreate --wait mcp-proxy || echo 'Check proxy status'
 echo 'Restored previous proxy files'
}
trap rollback EXIT
chmod 600 .env
printf '\nBRAIN_MCP_TOKEN=%s\n' "$token" >> .env
unset token
awk '{print} /^routes:[[:space:]]*$/ {print "  brain:\n    upstream: http://brain-mcp:8080/mcp\n    host_header: 127.0.0.1:37842\n    token_env: BRAIN_MCP_TOKEN"}' "$backup/routes.yaml" > routes.yaml
dc config --quiet
dc run --rm --no-deps mcp-proxy --check
dc up -d --no-build --no-deps --force-recreate --wait --wait-timeout 90 mcp-proxy
probe=$(dc exec -T mcp-proxy mcp-proxy --probe 2>&1 || true)
printf '%s\n' "$probe" | grep -E '/brain .*401' || die 'Brain probe failed'
trap - EXIT
echo 'BRAIN PROXY 401 OK - test the authenticated connector separately'
