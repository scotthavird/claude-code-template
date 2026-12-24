#!/bin/bash
# Checks REVIEW.md, the rules the built-in /code-review follows.
# Run from repo root: bash scripts/test-review-md.sh
#
# Static check: it needs no API key and no running session. See
# docs/best-practices.md for how REVIEW.md is read.
set -u

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MAX_LINES=40

# missing_paths DIR: prints each repo path in backticks in DIR/REVIEW.md that
# doesn't exist in DIR. A repo path contains a slash (`docs/features`) or is a
# file name with an extension (`README.md`). Slash commands, `.env`, commands
# with spaces and `file:line` examples aren't paths. Globs must match something.
missing_paths() {
  (
    cd "$1" || exit
    grep -oE '`[^`]+`' REVIEW.md | tr -d '`' | sort -u |
      grep -E '^[A-Za-z0-9_.*-]+(/[A-Za-z0-9_.*-]+)+/?$|^[A-Za-z0-9_*-]+(\.[A-Za-z0-9_*-]+)+$' |
      while IFS= read -r path; do
        case "$path" in
          # A bare name with a glob is a naming pattern: look in every folder.
          */*) compgen -G "$path" >/dev/null ;;
          *'*'*) [ -n "$(find . -name node_modules -prune -o -name .git -prune -o -name "$path" -print | head -1)" ] ;;
          *) [ -e "$path" ] ;;
        esac || printf 'path does not exist: %s\n' "$path"
      done
  )
}

# problems DIR: prints one line per problem, nothing if OK.
problems() {
  local lines
  if [ ! -f "$1/REVIEW.md" ]; then
    echo "REVIEW.md is missing"
    return
  fi
  grep -q '[^[:space:]]' "$1/REVIEW.md" || echo "REVIEW.md is empty"
  lines="$(awk 'END { print NR }' "$1/REVIEW.md")"
  [ "$lines" -le "$MAX_LINES" ] || echo "REVIEW.md has $lines lines, the limit is $MAX_LINES"
  grep -q 'REVIEW\.md' "$1/README.md" 2>/dev/null || echo "README.md doesn't mention REVIEW.md"
  # A project skill or command with this name replaces the built-in
  # /code-review, and REVIEW.md is then never read.
  if [ -e "$1/.claude/commands/code-review.md" ] ||
    grep -qsE "^name:[[:space:]]*[\"']?code-review[\"']?[[:space:]]*$" "$1"/.claude/skills/*/SKILL.md ||
    [ -e "$1/.claude/skills/code-review/SKILL.md" ]; then
    echo "a project skill or command named code-review replaces the built-in /code-review"
  fi
  missing_paths "$1"
}

pass=0
fail=0
ok() { printf '  PASS  %s\n' "$1"; pass=$((pass + 1)); }
ko() { printf '  FAIL  %s\n        %s\n' "$1" "$2"; fail=$((fail + 1)); }

# 1. The shipped file is good.
out="$(problems "$REPO_ROOT")"
[ -z "$out" ] && ok 'shipped REVIEW.md is valid' || ko 'shipped REVIEW.md is valid' "$out"

# 2. The check catches each way the file can rot, on a throwaway fixture.
TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT
fixture() {
  rm -rf "$TMP/repo"
  mkdir -p "$TMP/repo/docs" "$TMP/repo/.claude/skills"
  echo 'See REVIEW.md' >"$TMP/repo/README.md"
  printf 'Flag `.env` values. Skip `docs/` and `README.md`. Cite `src/app.ts:12`. Run `/code-review`.\n' >"$TMP/repo/REVIEW.md"
}
expect() { # name, expected text ('' = no problems)
  local got
  got="$(problems "$TMP/repo")"
  if [ "$got" = "$2" ]; then ok "$1"; else ko "$1" "expected '$2', got: '$got'"; fi
}

fixture
expect 'accepts a good file, ignoring backticks that are not paths' ''
rm "$TMP/repo/REVIEW.md"
expect 'catches a missing file' 'REVIEW.md is missing'
fixture; printf '\n  \n' >"$TMP/repo/REVIEW.md"
expect 'catches an empty file' 'REVIEW.md is empty'
fixture; yes 'rule' | head -41 >"$TMP/repo/REVIEW.md"
expect 'catches a file over the limit' 'REVIEW.md has 41 lines, the limit is 40'
fixture; echo 'nothing here' >"$TMP/repo/README.md"
expect 'catches a README without a mention' "README.md doesn't mention REVIEW.md"
fixture; echo 'Skip `docs/gone.md`.' >>"$TMP/repo/REVIEW.md"
expect 'catches a path that no longer exists' 'path does not exist: docs/gone.md'
fixture; mkdir "$TMP/repo/.claude/skills/code-review"
echo 'name: code-review' >"$TMP/repo/.claude/skills/code-review/SKILL.md"
expect 'catches a skill that replaces /code-review' \
  'a project skill or command named code-review replaces the built-in /code-review'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
