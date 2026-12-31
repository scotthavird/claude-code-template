#!/bin/bash
# Smoke tests for scripts/hooks/redact-secrets.sh.
# Run from repo root: bash scripts/hooks/test-redaction.sh
#
# Not named after the script: .claude/settings.json denies Claude any file
# with "secret" in its name. The fake keys are built at run time, so this file
# holds nothing that looks like a key. Needs no API key or network.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="${1:-$REPO_ROOT/scripts/hooks/redact-secrets.sh}"

# Fail rather than skip: a skipped security check looks like a passing one.
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is required"; exit 1; }

pass=0
fail=0

# check <name> <tool output> <expected output>
check() {
  local out got
  out="$(jq -nc --arg s "$2" '{tool_name: "Bash", tool_response: {stdout: $s}}' | bash "$HOOK")"
  if [ -z "$out" ]; then
    got="$2" # the hook prints nothing when it leaves the output alone
  else
    got="$(printf '%s' "$out" | jq -r '.hookSpecificOutput.updatedToolOutput.stdout')"
  fi
  if [ "$got" = "$3" ]; then
    printf '  PASS  %s\n' "$1"
    pass=$((pass + 1))
  else
    printf '  FAIL  %s\n' "$1"
    fail=$((fail + 1))
  fi
}

a() { printf "%0${1}d" 0 | tr 0 A; } # <n> letters
S='sk'
KEY="$S-$(a 24)"
R='[REDACTED-openai-style-key]'
ESC="$(printf '\033')"

# Words that end in "sk" are left alone.
for word in task disk risk desk; do
  id="$word-20261228-223919-claude-code-template"
  check "$word- id is kept" "$id" "$id"
done
path=".claude/worktrees/task-20261228-223919-ef0483/x"
check 'id inside a path is kept' "$path" "$path"

# Keys are still redacted wherever they can start.
check 'bare key' "$KEY" "$R"
check 'env assignment' "OPENAI_API_KEY=$KEY" "OPENAI_API_KEY=$R"
check 'quoted' "\"$KEY\"" "\"$R\""
check 'after an underscore' "my_$KEY" "my_$R"
check 'two keys' "$KEY $KEY" "$R $R"
check 'on a later line' "x
$KEY" "x
$R"
check 'project key' "$S-proj-$(a 24)" "$R"
check 'after an escaped newline' "x\\n$KEY" "x\\n$R"
check 'after a unicode escape' "x\\u0026$KEY" "x\\u0026$R"
check 'after a URL escape' "key%3D$KEY" "key%3D$R"
check 'after an ANSI color' "$ESC[32m$KEY$ESC[0m" "$ESC[32m$R$ESC[0m"
check 'key next to an id' "task-20261228-223919-claude-code $KEY" "task-20261228-223919-claude-code $R"

# The other key shapes.
check 'Anthropic key' "$S-ant-api03-$(a 24)" '[REDACTED-anthropic-key]'
check 'AWS access key' "AKI""A$(a 16)" '[REDACTED-aws-access-key]'
check 'GitHub token' "gh""p_$(a 36)" '[REDACTED-github-pat]'
check 'Slack token' "xo""xb-$(a 12)" '[REDACTED-slack-token]'
check 'plain text is untouched' 'hello world' 'hello world'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
