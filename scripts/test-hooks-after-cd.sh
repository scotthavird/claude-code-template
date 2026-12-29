#!/bin/bash
# Checks that every hook and the status line still work after a `cd`.
# Run from repo root: bash scripts/test-hooks-after-cd.sh
#
# Hooks run in the session's current folder, so a relative script path stops
# working after a cd and the hook is silently skipped. This runs each command
# from settings.json in a subfolder of a project copy. Needs no API key.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is required"; exit 1; }

pass=0
fail=0
ok() { printf '  PASS  %s\n' "$1"; pass=$((pass + 1)); }
ko() { printf '  FAIL  %s\n        %s\n' "$1" "$2"; fail=$((fail + 1)); }

# 1. No command names a script by relative path.
ANCHOR='bash "$CLAUDE_PROJECT_DIR"/'
for file in .claude/settings.json examples/hook-config-example.json; do
  commands="$(jq -r '.. | objects | select(.type? == "command") | .command' "$REPO_ROOT/$file")"
  relative="$(printf '%s\n' "$commands" | grep -vF "$ANCHOR")"
  if [ -z "$commands" ]; then
    ko "$file: paths are anchored" "found no commands"
  elif [ -n "$relative" ]; then
    ko "$file: paths are anchored" "$relative"
  else
    ok "$file: paths are anchored"
  fi
done

# 2. Each command from settings.json runs from a subfolder. The space in the
# project path catches missing quotes.
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT
PROJECT="$TMP/my project"
SUB="$PROJECT/sub/deep"
mkdir -p "$SUB" "$PROJECT/.claude"
cp -R "$REPO_ROOT/scripts" "$PROJECT/scripts"
cp -R "$REPO_ROOT/.claude/statusline" "$PROJECT/.claude/statusline"

PAYLOAD='{"session_id":"abcdef123456","tool_name":"Bash","tool_input":{"command":"git status"},"tool_response":{"stdout":"ok"}}'

run() { # command, payload; prints stdout and stderr
  (cd "$SUB" && printf '%s' "$2" |
    CLAUDE_PROJECT_DIR="$PROJECT" NOTIFY_AGENT_METHOD=none bash -c "$1" 2>&1)
}

while IFS= read -r command; do
  name="${command##*/}"
  if out="$(run "$command" "$PAYLOAD")"; then
    ok "$name runs from a subfolder"
  else
    ko "$name runs from a subfolder" "$out"
  fi
done < <(jq -r '.. | objects | select(.type? == "command") | .command' \
  "$REPO_ROOT/.claude/settings.json" | sort -u)

# 3. What the hooks write lands in the project root, not in the subfolder.
if [ -s "$PROJECT/logs/all-hooks.jsonl" ]; then
  ok 'logs/ is written to the project root'
else
  ko 'logs/ is written to the project root' 'no all-hooks.jsonl there'
fi
if ls "$PROJECT"/.claude/checkpoints/pre-compact-*.md >/dev/null 2>&1; then
  ok 'checkpoints are written to the project root'
else
  ko 'checkpoints are written to the project root' 'no checkpoint there'
fi
stray="$(ls -A "$SUB")"
if [ -z "$stray" ]; then ok 'nothing is written to the subfolder'; else
  ko 'nothing is written to the subfolder' "$stray"
fi

# 4. session-cost.sh reads the log from the project root.
printf '{"tool_name":"Bash","duration_ms":5}\n' >"$PROJECT/logs/PostToolUse-events.jsonl"
out="$(run 'bash "$CLAUDE_PROJECT_DIR"/scripts/hooks/session-cost.sh' "$PAYLOAD")"
case "$out" in
  *'top tools: Bash:5ms'*) ok 'session-cost.sh finds the log' ;;
  *) ko 'session-cost.sh finds the log' "$out" ;;
esac

# 5. format-on-save.sh runs the formatter in the project root. A stub npx
# records the folder it was called in.
mkdir "$TMP/bin"
printf '#!/bin/bash\npwd >"%s/npx-dir"\n' "$TMP" >"$TMP/bin/npx"
chmod +x "$TMP/bin/npx"
echo '{}' >"$PROJECT/package.json"
echo 'x' >"$SUB/a.md"
PATH="$TMP/bin:$PATH" run 'bash "$CLAUDE_PROJECT_DIR"/scripts/hooks/format-on-save.sh' \
  "$(jq -nc --arg f "$SUB/a.md" '{tool_input: {file_path: $f}}')" >/dev/null
if [ -f "$TMP/npx-dir" ] && [ "$(cat "$TMP/npx-dir")" -ef "$PROJECT" ]; then
  ok 'format-on-save.sh formats from the project root'
else
  ko 'format-on-save.sh formats from the project root' "$(cat "$TMP/npx-dir" 2>&1)"
fi

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
