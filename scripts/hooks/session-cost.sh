#!/bin/bash
# Stop hook. Prints a one-line session cost summary to stderr (which
# Claude Code surfaces in the UI) plus a per-tool breakdown if the
# corresponding JSONL log file exists.
#
# Per-tool breakdown uses the duration_ms field added to PostToolUse
# payloads in v2.1.121. The model and context window size come from the
# `model` and `context_window.context_window_size` fields that Stop hooks
# receive since v2.1.345; on older versions they are left out.
# The hook never blocks (always exit 0).

set -u

payload="$(cat)"

if ! command -v jq >/dev/null 2>&1; then
  exit 0
fi

cost="$(printf '%s' "$payload"   | jq -r '.cost.total_cost_usd   // 0' 2>/dev/null)"
dur_ms="$(printf '%s' "$payload" | jq -r '.cost.total_duration_ms // 0' 2>/dev/null)"
turns="$(printf '%s' "$payload"  | jq -r '.num_turns              // 0' 2>/dev/null)"

dur_s=$(( dur_ms / 1000 ))
min=$(( dur_s / 60 ))
sec=$(( dur_s % 60 ))

printf 'Session: %s turns · %dm%ds · $%s' "$turns" "$min" "$sec" "$cost" >&2

# Model and context window size (v2.1.345+). Each is omitted when missing.
model="$(printf '%s' "$payload" | jq -r '.model | strings' 2>/dev/null)"
context="$(printf '%s' "$payload" | jq -r '
    .context_window.context_window_size | numbers
    | if . >= 1000000 then "\(. / 100000 | floor / 10)M"
      elif . >= 1000 then "\(. / 1000 | floor)k"
      else tostring end
  ' 2>/dev/null)"
[ -n "$model" ] && printf ' · %s' "$model" >&2
[ -n "$context" ] && printf ' · %s context' "$context" >&2

# Per-tool timing for this session, from the entries log-hook-event.sh writes
# (the hook payload is under full_input).
posttool_log="${CLAUDE_PROJECT_DIR:-.}/logs/PostToolUse-events.jsonl"
if [ -f "$posttool_log" ]; then
  session="$(printf '%s' "$payload" | jq -r '.session_id // empty' 2>/dev/null)"
  top="$(jq -rn --arg session "$session" '
      [inputs | .full_input
        | select(.duration_ms != null and .session_id == $session)
        | {tool: .tool_name, ms: .duration_ms}]
      | group_by(.tool)
      | map({tool: .[0].tool, total_ms: (map(.ms) | add), count: length})
      | sort_by(-.total_ms)
      | .[0:3]
      | map("\(.tool):\(.total_ms)ms×\(.count)")
      | join(" ")
    ' "$posttool_log" 2>/dev/null)"
  if [ -n "$top" ] && [ "$top" != "null" ]; then
    printf ' · top tools: %s' "$top" >&2
  fi
fi

printf '\n' >&2
exit 0
