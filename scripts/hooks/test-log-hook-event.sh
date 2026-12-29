#!/bin/bash
# Smoke tests for scripts/log-hook-event.sh and the scripts that read its
# logs (analyze-logs.py, session-cost.sh).
# Run from repo root: bash scripts/hooks/test-log-hook-event.sh
#
# Runs the logger with /bin/bash, which is 3.2 on macOS.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP  jq not installed"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cd "$TMP" || exit 1

pass=0
fail=0

# check <name> <want> <got>
check() {
  if [ "$2" = "$3" ]; then
    printf '  PASS  %s\n' "$1"
    pass=$((pass + 1))
  else
    printf '  FAIL  %s\n        want: %s\n        got:  %s\n' "$1" "$2" "$3"
    fail=$((fail + 1))
  fi
}

log() { printf '%s' "$1" | /bin/bash "$REPO_ROOT/scripts/log-hook-event.sh" 2>/dev/null; }

log '{"session_id":"s1","hook_event_name":"PostToolUse","tool_name":"Bash","tool_input":{"command":"printf \"a\\nb\""},"duration_ms":120}'
check 'logger exits 0' 0 "$?"
log '{"session_id":"s2","hook_event_name":"PostToolUse","tool_name":"Read","tool_input":{"file_path":"x"},"duration_ms":900}'
log '{"session_id":"s1","hook_event_name":"Stop"}'

check 'one line per event' 3 "$(wc -l <logs/all-hooks.jsonl | tr -d ' ')"
check 'event, tool and arguments are read from the payload' \
  '["PostToolUse","Bash",{"command":"printf \"a\\nb\""}]' \
  "$(head -1 logs/all-hooks.jsonl | jq -c '[.event_type, .tool_name, .tool_arguments]')"
check 'timestamp is ISO 8601' true \
  "$(head -1 logs/all-hooks.jsonl | jq '.timestamp | test("^\\d{4}-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\dZ$")')"
check 'per-event file' 2 "$(wc -l <logs/PostToolUse-events.jsonl | tr -d ' ')"

if command -v python3 >/dev/null 2>&1; then
  check 'analyze-logs.py reads the log' 'Total events logged: 3' \
    "$(python3 "$REPO_ROOT/scripts/analyze-logs.py" | grep 'Total events')"
  check 'analyze-logs.py filters by tool' 'Total events logged: 1' \
    "$(python3 "$REPO_ROOT/scripts/analyze-logs.py" --tool Bash | grep 'Total events')"
fi

check 'session-cost.sh times only this session' 'top tools: Bash:120ms×1' \
  "$(printf '{"session_id":"s1"}' | bash "$REPO_ROOT/scripts/hooks/session-cost.sh" 2>&1 | grep -o 'top tools.*')"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
exit "$fail"
