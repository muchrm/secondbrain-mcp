#!/bin/sh
set -eu

script=${1:-"$(dirname "$0")/../scripts/start.sh"}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

fail() {
 echo "$case_name: $*" >&2
 cat "$TEST_ROOT/output" >&2
 exit 1
}

# Redirect the startup script to disposable state and vault directories.
sed 's|/state/|"$TEST_ROOT"/state/|g; s|/vault|"$TEST_ROOT"/vault|g' "$script" > "$tmp/start.sh"
mkdir "$tmp/bin"
cat > "$tmp/bin/obsidian-mcp" <<'STUB'
#!/bin/sh
set -eu

state=$TEST_ROOT/state
profile=$state/access.json
token=$state/brain.token

interrupt_after() {
 if [ "${FAIL_STEP:-}" = "$1" ]; then
  printf 'abandoned lock\n' > "$profile.lock"
  printf 'incomplete setup\n' > "$state/data/partial"
  exit 42
 fi
}

case "$*" in
 "access init $TEST_ROOT/vault --access-file $profile")
  echo init >> "$TEST_ROOT/calls"
  mkdir "$state/data"
  (set -C; printf 'initialized\n' > "$profile")
  interrupt_after init
  ;;
 "access client add brain --access-file $profile --file index.md --directory wiki/projects --role reader --token-out $token")
  echo client-add >> "$TEST_ROOT/calls"
  printf 'brain reader\n' >> "$profile"
  (set -C; printf 'test-token\n' > "$token")
  interrupt_after client-add
  ;;
 "access grant brain --access-file $profile --directory inbox --role editor")
  echo grant >> "$TEST_ROOT/calls"
  # Leave a partial profile write when this command is interrupted.
  printf 'inbox ' >> "$profile"
  interrupt_after grant
  printf 'editor\n' >> "$profile"
  printf 'ready\n' > "$state/data/initialized"
  ;;
 "access validate --access-file $profile")
  echo validate >> "$TEST_ROOT/calls"
  cmp "$TEST_ROOT/expected-profile" "$profile"
  ;;
 "--http --host 127.0.0.1 --access-file $profile $TEST_ROOT/vault")
  echo serve >> "$TEST_ROOT/calls"
  ;;
 *)
  printf 'Unexpected obsidian-mcp arguments: %s\n' "$*" >&2
  exit 1
  ;;
esac
STUB
chmod +x "$tmp/bin/obsidian-mcp"

new_case() {
 case_name=$1
 TEST_ROOT=$tmp/$case_name
 export TEST_ROOT
 mkdir -p "$TEST_ROOT/state" "$TEST_ROOT/vault/inbox"
 touch "$TEST_ROOT/vault/index.md" "$TEST_ROOT/calls"
 printf 'initialized\nbrain reader\ninbox editor\n' > "$TEST_ROOT/expected-profile"
}

start() {
 HOME="$TEST_ROOT/home" PATH="$tmp/bin:$PATH" FAIL_STEP=${1:-} \
  sh "$tmp/start.sh" > "$TEST_ROOT/output" 2>&1
}

expect_calls() {
 printf '%s\n' "$@" > "$TEST_ROOT/expected-calls"
 cmp -s "$TEST_ROOT/expected-calls" "$TEST_ROOT/calls" || fail "unexpected calls"
}

expect_unchanged_state() {
 diff -r "$TEST_ROOT/before" "$TEST_ROOT/state" || fail "state changed"
}

for step in init client-add grant; do
 new_case "retry-$step"
 status=0
 start "$step" || status=$?
 [ "$status" -eq 42 ] || fail "expected interruption at $step, got exit $status"
 [ -s "$TEST_ROOT/state/access.json" ] || fail "stub did not write partial profile"
 : > "$TEST_ROOT/calls"
 start || fail "restart did not recover from $step interruption"
 [ ! -e "$TEST_ROOT/state/setup-incomplete" ] || fail "setup marker remains after recovery"
 [ ! -e "$TEST_ROOT/state/access.json.lock" ] || fail "partial lock remains after recovery"
 [ ! -e "$TEST_ROOT/state/data/partial" ] || fail "partial data remains after recovery"
 [ -s "$TEST_ROOT/state/data/initialized" ] || fail "initialized data is missing"
 [ -s "$TEST_ROOT/state/brain.token" ] || fail "token is missing after recovery"
 cmp -s "$TEST_ROOT/expected-profile" "$TEST_ROOT/state/access.json" || fail "profile lacks the inbox editor grant"
 expect_calls init client-add grant validate serve
done

new_case complete-restart
start || fail "initial setup failed"
printf 'retained data\n' > "$TEST_ROOT/state/data/retained"
cp -R "$TEST_ROOT/state" "$TEST_ROOT/before"
: > "$TEST_ROOT/calls"
start || fail "restart with complete state failed"
expect_calls validate serve
expect_unchanged_state

new_case missing-token
start || fail "initial setup failed"
rm "$TEST_ROOT/state/brain.token"
cp -R "$TEST_ROOT/state" "$TEST_ROOT/before"
: > "$TEST_ROOT/calls"
if start; then fail "startup accepted a missing token"; fi
[ ! -s "$TEST_ROOT/calls" ] || fail "obsidian-mcp was called with a missing token"
expect_unchanged_state

for remaining in token data both; do
 new_case "missing-profile-$remaining"
 start || fail "initial setup failed"
 rm "$TEST_ROOT/state/access.json"
 case "$remaining" in
  token) rm -r "$TEST_ROOT/state/data" ;;
  data) rm "$TEST_ROOT/state/brain.token" ;;
 esac
 cp -R "$TEST_ROOT/state" "$TEST_ROOT/before"
 : > "$TEST_ROOT/calls"
 if start; then fail "startup accepted a missing profile with $remaining left"; fi
 [ ! -s "$TEST_ROOT/calls" ] || fail "obsidian-mcp was called with a missing profile"
 expect_unchanged_state
done

echo 'Startup recovery tests passed'
