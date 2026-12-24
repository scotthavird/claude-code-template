#!/bin/bash
# Checks the MCP parameter deny rules in .claude/settings.json.
# Run from repo root: bash scripts/test-mcp-permission-rules.sh
#
# Static check: it parses the settings and .mcp.json, so it needs no API key
# and no running session. See docs/permission-modes.md for the rule syntax.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SETTINGS="$REPO_ROOT/.claude/settings.json"
MCP="$REPO_ROOT/.mcp.json"

# Fail rather than skip: a skipped security check looks like a passing one.
command -v jq >/dev/null 2>&1 || { echo "FAIL  jq is required"; exit 1; }

# Rules that must be in permissions.deny.
REQUIRED="Read(.env)
Read(.env.*)
Read(./secrets/**)
ReadMcpResourceTool(uri:*.env*)
ReadMcpResourceTool(uri:*secrets/*)
mcp__filesystem__move_file(source:*secrets)"
for target in read_file:path read_text_file:path read_media_file:path \
  read_multiple_files:paths write_file:path append_file:path edit_file:path \
  copy_file:source move_file:source; do
  for glob in '*.env*' '*secrets/*'; do
    REQUIRED="$REQUIRED
mcp__filesystem__${target%%:*}(${target#*:}:$glob)"
  done
done

# problems SETTINGS_JSON MCP_JSON: prints one line per problem, nothing if OK.
problems() {
  jq -rn --argjson s "$1" --argjson m "$2" --arg required "$REQUIRED" '
    ($s.permissions.deny // []) as $deny
    | ($m.mcpServers // {} | keys | map(gsub("[^A-Za-z0-9_-]"; "_"))) as $servers
    | (($required | split("\n")) - $deny | .[] | "missing deny rule: \(.)"),
      ($deny + ($s.permissions.ask // []) | .[]
        | select(startswith("mcp__") and contains("("))
        | . as $rule
        | (if any($servers[]; . as $n | $rule | startswith("mcp__\($n)__")) | not
           then "server not in .mcp.json: \($rule)" else empty end),
          # Claude Code skips parameter rules for a whole server or a tool glob.
          (if test("^mcp__[^(*]+__[^(*]+\\([^:()]+:.+\\)$") | not
           then "not a mcp__server__tool(param:value) rule: \($rule)" else empty end))
  ' || echo "could not parse the settings"
}

pass=0
fail=0
ok() { printf '  PASS  %s\n' "$1"; pass=$((pass + 1)); }
ko() { printf '  FAIL  %s\n        %s\n' "$1" "$2"; fail=$((fail + 1)); }

settings="$(jq -c . "$SETTINGS")" || { echo "FAIL  $SETTINGS is not valid JSON"; exit 1; }
mcp="$(jq -c . "$MCP")" || { echo "FAIL  $MCP is not valid JSON"; exit 1; }

# 1. The shipped files are good.
out="$(problems "$settings" "$mcp")"
[ -z "$out" ] && ok 'shipped rules are present and name a configured server' ||
  ko 'shipped rules are present and name a configured server' "$out"

# 2. The check catches each way the rules can rot.
expect() { # name, expected text, settings, mcp
  local got
  got="$(problems "$3" "$4")"
  case "$got" in
    *"$2"*) ok "$1" ;;
    *) ko "$1" "expected '$2', got: $got" ;;
  esac
}
expect 'catches a removed rule' 'missing deny rule: mcp__filesystem__write_file(path:*.env*)' \
  "$(printf '%s' "$settings" | jq -c '.permissions.deny -= ["mcp__filesystem__write_file(path:*.env*)"]')" "$mcp"
expect 'catches a server missing from .mcp.json' 'server not in .mcp.json: mcp__filesystem__' \
  "$settings" "$(printf '%s' "$mcp" | jq -c 'del(.mcpServers.filesystem)')"
expect 'catches a tool glob, which Claude Code skips' 'not a mcp__server__tool(param:value) rule' \
  "$(printf '%s' "$settings" | jq -c '.permissions.deny += ["mcp__filesystem__*(path:x)"]')" "$mcp"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
