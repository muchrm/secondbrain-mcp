set -eu
umask 077
mkdir -p "$HOME"
cd "$HOME"
test -r /vault/index.md || { echo 'Index inaccessible'; exit 1; }
test -w /vault/inbox || { echo 'Inbox is not writable by the service user'; exit 1; }
p=/state/access.json
m=/state/setup-incomplete
# The marker exists only while first setup is unfinished, before any server starts.
# Without it, existing access state is never removed.
if [ -e "$m" ]; then
 echo 'Previous first-time setup did not finish; starting it again' >&2
 rm -rf "$p" "$p.lock" /state/brain.token /state/data
fi
if [ ! -e "$p" ]; then
 if [ -e /state/brain.token ] || [ -e /state/data ]; then
  echo 'Access profile is missing but other access state exists; restore it before starting' >&2
  exit 1
 fi
 : > "$m"
 obsidian-mcp access init /vault --access-file "$p" >/dev/null
 obsidian-mcp access client add brain --access-file "$p" --file index.md --directory wiki/projects --role reader --token-out /state/brain.token >/dev/null
 obsidian-mcp access grant brain --access-file "$p" --directory inbox --role editor >/dev/null
 test -s /state/brain.token
 rm "$m"
fi
test -s /state/brain.token || { echo 'Access token is missing; restore it before starting' >&2; exit 1; }
obsidian-mcp access validate --access-file "$p" >/dev/null
exec obsidian-mcp --http --host 127.0.0.1 --access-file "$p" /vault
