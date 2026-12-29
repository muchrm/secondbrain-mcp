set -eu
umask 077
mkdir -p "$HOME"
cd "$HOME"
test -r /vault/index.md || { echo 'Index inaccessible'; exit 1; }
test -w /vault/inbox || { echo 'Inbox is not writable by the service user'; exit 1; }
p=/state/access.json
if [ ! -f "$p" ]; then
 obsidian-mcp access init /vault --access-file "$p" >/dev/null
 obsidian-mcp access client add brain --access-file "$p" --file index.md --directory wiki/projects --role reader --token-out /state/brain.token >/dev/null
 obsidian-mcp access grant brain --access-file "$p" --directory inbox --role editor >/dev/null
fi
test -s /state/brain.token
obsidian-mcp access validate --access-file "$p" >/dev/null
exec obsidian-mcp --http --host 127.0.0.1 --access-file "$p" /vault
