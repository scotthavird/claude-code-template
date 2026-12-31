#!/bin/bash
# Smoke tests for scripts/hooks/session-cost.sh.
# Run from repo root: bash scripts/hooks/test-session-cost.sh
#
# Pipes Stop payloads (https://code.claude.com/docs/en/hooks#stop-input)
# into the hook and checks the line it prints to stderr. Needs no API key
# and makes no network calls.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$REPO_ROOT/scripts/hooks/session-cost.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP  jq not installed"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

pass=0
fail=0

# check <name> <payload> <expected stderr>. Runs in $TMP so the hook only
# sees the logs/ directory a test creates there.
check() {
  local out rc
  out="$(cd "$TMP" && printf '%s' "$2" | bash "$HOOK" 2>&1 >/dev/null)"
  rc=$?
  if [ "$rc" -eq 0 ] && [ "$out" = "$3" ]; then
    printf '  PASS  %s\n' "$1"
    pass=$((pass + 1))
  else
    printf '  FAIL  %s\n        rc=%s\n        want: %s\n        got:  %s\n' "$1" "$rc" "$3" "$out"
    fail=$((fail + 1))
  fi
}

COST='"hook_event_name":"Stop","stop_hook_active":false,"num_turns":3,"cost":{"total_cost_usd":0.42,"total_duration_ms":65000}'
BASE='Session: 3 turns · 1m5s · $0.42'

check 'model + 1M window' \
  "{$COST,\"model\":\"claude-opus-5-5\",\"context_window\":{\"context_window_size\":1000000}}" \
  "$BASE · claude-opus-5-5 · 1M context"
check 'model + 200k window' \
  "{$COST,\"model\":\"claude-haiku-4-5\",\"context_window\":{\"context_window_size\":200000}}" \
  "$BASE · claude-haiku-4-5 · 200k context"
check 'neither field (before v2.1.345) -> previous output' "{$COST}" "$BASE"
check 'null fields -> previous output' "{$COST,\"model\":null,\"context_window\":null}" "$BASE"
check 'model only' "{$COST,\"model\":\"claude-opus-5-5\"}" "$BASE · claude-opus-5-5"
check 'context window only' \
  "{$COST,\"context_window\":{\"context_window_size\":200000}}" "$BASE · 200k context"

mkdir -p "$TMP/logs"
printf '%s\n' \
  '{"full_input":{"session_id":"s1","tool_name":"Bash","duration_ms":120}}' \
  '{"full_input":{"session_id":"s1","tool_name":"Bash","duration_ms":80}}' \
  >"$TMP/logs/PostToolUse-events.jsonl"
check 'top tools stay last' \
  "{$COST,\"session_id\":\"s1\",\"model\":\"claude-opus-5-5\",\"context_window\":{\"context_window_size\":1000000}}" \
  "$BASE · claude-opus-5-5 · 1M context · top tools: Bash:200ms×2"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
exit "$fail"
