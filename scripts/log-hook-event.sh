#!/bin/bash

# Hook event logging script for Claude Code Template
# This script logs all hook events to JSON files for later analysis
# (one JSON object per line). Works with the Bash 3.2 that macOS ships.

# Hooks run in the session's current folder, so anchor the logs to the project.
LOG_DIR="${CLAUDE_PROJECT_DIR:-.}/logs"
mkdir -p "$LOG_DIR"

HOOK_INPUT=$(cat)

LOG_ENTRY=$(printf '%s' "$HOOK_INPUT" | jq -c '{
    timestamp: (now | todate),
    event_type: (.hook_event_name // "unknown"),
    tool_name: (.tool_name // "unknown"),
    tool_arguments: (.tool_input // {}),
    full_input: .
  }')
[ -z "$LOG_ENTRY" ] && exit 0

EVENT_TYPE=$(printf '%s' "$LOG_ENTRY" | jq -r '.event_type')

# Log to both daily file and general events file
DATE=$(date +"%Y-%m-%d")
printf '%s\n' "$LOG_ENTRY" >> "$LOG_DIR/hooks-${DATE}.jsonl"
printf '%s\n' "$LOG_ENTRY" >> "$LOG_DIR/all-hooks.jsonl"

# Also log to event-specific file for easier filtering
# (session-cost.sh reads PostToolUse-events.jsonl)
printf '%s\n' "$LOG_ENTRY" >> "$LOG_DIR/${EVENT_TYPE}-events.jsonl"

# Output success message (optional, can be removed for cleaner logs)
echo "Logged $EVENT_TYPE event" >&2

exit 0
