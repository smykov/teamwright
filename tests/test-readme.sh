#!/usr/bin/env bash
# Regression: the counts and lists in README.md, docs/README.md and CLAUDE.md match the kit.
. "$(dirname "$0")/lib.sh"
echo "readme"
cd "$KIT" || exit 1
num() { sed -n "s/^- \*\*\([0-9]*\) $1.*/\1/p" README.md; }
expect_rc "README: number of commands" "$(find skills -name SKILL.md | wc -l | tr -d ' ')" "$(num commands)"
expect_rc "README: number of role agents" "$(find template/.claude/agents -name '*.md' | wc -l | tr -d ' ')" "$(num 'role agents')"
expect_rc "README: number of principles" "$(grep -c '^### P-0\|^## P-0' template/PRINCIPLES.md)" "$(num principles)"
hooks="$(find template/scripts/hooks -maxdepth 1 -type f ! -name '_*' ! -name '*.conf' ! -name '*.pyc')"
expect_rc "README: number of hooks" "$(printf '%s\n' "$hooks" | wc -l | tr -d ' ')" "$(num hooks)"
missing=""
for f in $hooks template/scripts/tw-*; do grep -qF "]($f)" README.md || missing="$missing $f"; done
expect_rc "README: every hook and tool that gets installed has a row" "" "$missing"
missing=""
for f in providers/*/*.md; do grep -qF "]($f)" README.md || missing="$missing $f"; done
expect_rc "README: every tool adapter is linked" "" "$missing"
missing=""
for d in skills/*/; do
  s="$(basename "$d")"
  grep -qF "](skills/$s/SKILL.md)" README.md || missing="$missing README:$s"
  grep '^- \[Commands\]' docs/README.md | grep -qF "\`$s\`" || missing="$missing docs/README:$s"
  grep '^- .skills/. ' CLAUDE.md | grep -qE "[\`:]$s\`" || missing="$missing CLAUDE:$s"
done
expect_rc "every command is listed in README, docs/README and CLAUDE.md" "" "$missing"
missing=""
for f in scripts/tw-*.py; do grep -qF "$(basename "$f")" CLAUDE.md || missing="$missing $f"; done
expect_rc "CLAUDE.md names every script" "" "$missing"
finish
