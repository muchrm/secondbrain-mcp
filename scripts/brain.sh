#!/bin/bash
set -euo pipefail
umask 077
die(){ echo "$*" >&2; exit 1; }
cd "$(dirname "$0")/.."
case "${1:-up}" in
  status) docker compose ps; exit ;;
  stop) docker compose down; exit ;;
  connect) exec bash scripts/connect.sh ;;
  up) ;;
  *) die 'Usage: bash scripts/brain.sh [up|status|stop|connect]' ;;
esac
vault="${BRAIN_VAULT:-$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/SecondBrain}"
for item in "$vault" "$vault/index.md" "$vault/wiki" "$vault/wiki/projects" "$vault/inbox"; do
 [[ -e "$item" && ! -L "$item" ]] || die "Missing or linked: $item"
done
[[ -f "$vault/index.md" && -d "$vault/inbox" && -d "$vault/wiki/projects" ]] || die 'Check vault folders'
docker network inspect mcp-internal >/dev/null
docker image inspect secondbrain-check:6.0.1-ca >/dev/null
export BRAIN_VAULT="$vault"
for script in scripts/start.sh nginx.conf; do
 [[ -r "$script" ]] || die "Missing $script"
done
docker compose config --quiet
docker volume create secondbrain-local_state >/dev/null
docker volume create secondbrain-local_root >/dev/null
docker run --rm --network none --read-only --security-opt no-new-privileges --cap-drop ALL --cap-add CHOWN -v secondbrain-local_state:/state -v secondbrain-local_root:/vault secondbrain-check:6.0.1-ca sh -ec '
 mkdir -p /vault/.obsidian-mcp /vault/inbox /vault/wiki/projects
 test -e /vault/index.md || touch /vault/index.md
 if [ "$(stat -c %u /state)" = 0 ]; then chmod 700 /state; chown 65534:65534 /state; fi'
if ! docker compose up -d --wait --wait-timeout 100; then
 docker compose logs --tail 12 brain-mcp brain-forward
 exit 1
fi
docker compose exec -T brain-mcp obsidian-mcp access doctor --access-file /state/access.json --token-file /state/brain.token --path index.md
echo 'BRAIN INTERNAL OK'
