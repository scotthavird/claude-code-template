#!/bin/bash
# Checks the opt-in write block, permissions.blockWritesOutsideWorkingDirectories.
# Run from repo root: bash scripts/test-write-boundary.sh
#
# The key ships commented out in .claude/settings.local.json.example and stays
# out of .claude/settings.json, because it stops plain background sessions from
# editing. Static check: it needs no API key and no running session. See
# docs/permission-modes.md.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SHARED="$REPO_ROOT/.claude/settings.json"
EXAMPLE="$REPO_ROOT/.claude/settings.local.json.example"

# Fail rather than skip: a skipped security check looks like a passing one.
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is required"; exit 1; }

# problems SHARED_JSON EXAMPLE_JSON: prints one line per problem, nothing if OK.
problems() {
  jq -rn --argjson s "$1" --argjson e "$2" '
    "blockWritesOutsideWorkingDirectories" as $key
    | (if [$s | .. | objects | has($key)] | any
       then "the shared settings set \($key); it is opt-in" else empty end),
      (if $e.permissions["// \($key)"] != true
       then "the example needs \"// \($key)\": true inside permissions" else empty end),
      (if [$e | .. | objects | has($key)] | any
       then "the example turns \($key) on; keep it commented out" else empty end)
  ' || echo "could not parse the settings"
}

pass=0
fail=0
ok() { printf '  PASS  %s\n' "$1"; pass=$((pass + 1)); }
ko() { printf '  FAIL  %s\n        %s\n' "$1" "$2"; fail=$((fail + 1)); }

shared="$(jq -c . "$SHARED")" || { echo "FAIL  $SHARED is not valid JSON"; exit 1; }
example="$(jq -c . "$EXAMPLE")" || { echo "FAIL  $EXAMPLE is not valid JSON"; exit 1; }

# 1. The shipped files are good.
out="$(problems "$shared" "$example")"
[ -z "$out" ] && ok 'opt-in key is in the example and off in the shared settings' ||
  ko 'opt-in key is in the example and off in the shared settings' "$out"

# 2. The check catches each way this can rot.
expect() { # name, expected text, shared, example
  local got
  got="$(problems "$3" "$4")"
  case "$got" in
    *"$2"*) ok "$1" ;;
    *) ko "$1" "expected '$2', got: $got" ;;
  esac
}
edit() { printf '%s' "$1" | jq -c "$2"; }
KEY=blockWritesOutsideWorkingDirectories
expect 'catches the key removed from the example' 'the example needs' \
  "$shared" "$(edit "$example" "del(.permissions[\"// $KEY\"])")"
expect 'catches a value that is not true' 'the example needs' \
  "$shared" "$(edit "$example" ".permissions[\"// $KEY\"] = \"true\"")"
expect 'catches the key outside permissions' 'the example needs' \
  "$shared" "$(edit "$example" "del(.permissions[\"// $KEY\"]) | .[\"// $KEY\"] = true")"
expect 'catches the example turning it on' 'keep it commented out' \
  "$shared" "$(edit "$example" ".permissions.$KEY = true")"
expect 'catches the shared settings turning it on' 'it is opt-in' \
  "$(edit "$shared" ".permissions.$KEY = true")" "$example"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
