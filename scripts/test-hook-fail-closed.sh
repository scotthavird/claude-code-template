#!/bin/bash
# Checks that the dangerous-bash guard fails closed and no other hook does.
# Run from repo root: bash scripts/test-hook-fail-closed.sh
#
# Static check plus direct runs of the script: it needs no API key and no
# running session. See docs/hooks-cookbook.md, "Fail closed or fail open".
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SETTINGS="$REPO_ROOT/.claude/settings.json"
EXAMPLE="$REPO_ROOT/examples/hook-config-example.json"

# Fail rather than skip: a skipped security check looks like a passing one.
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is required"; exit 1; }

# problems JSON: prints one line per problem, nothing if OK.
problems() {
  printf '%s' "$1" | jq -r '
    def guard: (.command? // "" | tostring | contains("block-dangerous-bash.sh"));
    [.. | objects | .PreToolUse? // empty | .[] | select(.matcher == "Bash")
      | .hooks[] | select(guard)] as $guards
    | (if ($guards | length) != 1
       then "expected one PreToolUse Bash guard, found \($guards | length)" else empty end),
      ($guards[]
       | (if .onFailure != "block" then "the guard does not set onFailure to block" else empty end),
         (if .command | contains("$CLAUDE_PROJECT_DIR") | not
          then "the guard path is relative; a cd would block all Bash" else empty end),
         (if .async or .asyncRewake
          then "the guard is async, so onFailure has no effect" else empty end)),
      (.. | objects | select(has("onFailure") and (guard | not))
       | "another hook sets onFailure: \(.command // .url // .tool)")
  ' || echo "could not parse the settings"
}

pass=0
fail=0
ok() { printf '  PASS  %s\n' "$1"; pass=$((pass + 1)); }
ko() { printf '  FAIL  %s\n        %s\n' "$1" "$2"; fail=$((fail + 1)); }

settings="$(jq -c . "$SETTINGS")" || { echo "FAIL  $SETTINGS is not valid JSON"; exit 1; }
example="$(jq -c . "$EXAMPLE")" || { echo "FAIL  $EXAMPLE is not valid JSON"; exit 1; }

# 1. The shipped files are good.
clean() { # name, json
  local out
  out="$(problems "$2")"
  if [ -z "$out" ]; then ok "$1"; else ko "$1" "$out"; fi
}
clean 'settings: only the guard fails closed' "$settings"
clean 'example: only the guard fails closed' "$example"

# 2. The check catches each way this can rot.
expect() { # name, expected text, jq edit
  local got
  got="$(problems "$(printf '%s' "$settings" | jq -c "$3")")"
  case "$got" in
    *"$2"*) ok "$1" ;;
    *) ko "$1" "expected '$2', got: $got" ;;
  esac
}
G='(.hooks.PreToolUse[].hooks[] | select(.command | contains("block-dangerous-bash.sh")))'
expect 'catches onFailure removed' 'does not set onFailure' "del($G.onFailure)"
expect 'catches onFailure "continue"' 'does not set onFailure' "$G.onFailure = \"continue\""
expect 'catches a relative path' 'path is relative' \
  "$G.command = \"bash scripts/hooks/block-dangerous-bash.sh\""
expect 'catches an async guard' 'is async' "$G.async = true"
expect 'catches the guard unwired' 'found 0' "del($G)"
expect 'catches onFailure on another hook' 'another hook sets' \
  '.hooks.Stop[0].hooks[0].onFailure = "block"'

# 3. The guard's exit codes, run with the command from settings.json and from
# another folder, as after a cd. Only 0 and 2 are verdicts; the rest are failures.
GUARD="$(printf '%s' "$settings" | jq -r "$G.command")"
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT

exits() { # name, expected code, payload, [PATH]
  local got
  got="$(cd "$TMP" && printf '%s' "$3" |
    CLAUDE_PROJECT_DIR="$REPO_ROOT" PATH="${4:-$PATH}" /bin/bash -c "$GUARD" 2>&1 >/dev/null
    echo "exit=$?")"
  case "$got" in
    *"exit=$2") ok "$1" ;;
    *) ko "$1" "expected exit=$2, got: $got" ;;
  esac
}
exits 'git status is allowed' 0 '{"tool_input":{"command":"git status"}}'
exits 'a grep with no match is allowed' 0 '{"tool_input":{"command":"grep nope README.md"}}'
exits 'an empty command is allowed' 0 '{"tool_input":{"command":""}}'
exits 'a dangerous command is blocked' 2 '{"tool_input":{"command":"rm -rf / --no-preserve-root"}}'
exits 'an unreadable payload is blocked' 2 'not json'

# A PATH with everything the guard needs except jq.
for tool in bash cat sed tr grep; do ln -s "$(command -v "$tool")" "$TMP/$tool"; done
exits 'a missing jq is blocked' 2 '{"tool_input":{"command":"git status"}}' "$TMP"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
