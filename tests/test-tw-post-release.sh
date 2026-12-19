#!/usr/bin/env bash
# Regression: scripts/tw-post-release - docs/post-release.md is built from the open follow-up
# lines marked [post-release]; the lines stay the record.
. "$(dirname "$0")/lib.sh"
echo "tw-post-release"
new_repo "$TMP/repo"
cp "$KIT/template/scripts/tw-post-release" scripts/
mkdir -p docs/tasks/T-1.follow-ups docs/tasks/T-2.follow-ups
cat > docs/tasks/T-1.follow-ups/r1.md <<'MD'
- [ ] T-1 r1#1 Medium docs-drift: README names the old flag (README.md:4) [post-release]
- [ ] T-1 r1#2 Low maintainability: long function (a.py:10)
- [x] T-1 r1#3 High correctness: off by one (a.py:2) [post-release] — closed: fixed in T-3
MD
cat > docs/tasks/T-2.follow-ups/dev.md <<'MD'
- [ ] T-2 dev#1 Low scope: a nicer empty state (ui/list.tsx) [post-release]
- [ ] T-2 r2#1 High performance: N+1 query (db.py:40) [post-release]
MD
pr() { python3 scripts/tw-post-release "$@" > "$TMP/out" 2>&1; }
pr --check; expect_rc "--check: the file is missing" 1 "$?"
grep -q "missing" "$TMP/out" && ok "--check says missing" || bad "--check says missing" "$(cat "$TMP/out")"
pr; expect_rc "builds docs/post-release.md" 0 "$?"
F=docs/post-release.md
grep -q "3 item(s) from 2 task(s)" "$F" && ok "only open, marked lines count" || bad "count" "$(cat "$F")"
grep -q "long function" "$F" && bad "an unmarked line is left out" || ok "an unmarked line is left out"
grep -q "off by one" "$F" && bad "a closed line is left out" || ok "a closed line is left out"
[ "$(grep -n '^## ' "$F" | head -1)" = "$(grep -n '^## High (1)' "$F")" ] && ok "highest severity first" || bad "order" "$(cat "$F")"
grep -q "N+1 query (db.py:40) — \`docs/tasks/T-2.follow-ups/dev.md\`" "$F" && ok "each line names its file" || bad "file named" "$(cat "$F")"
grep -q "^- .*\[post-release\]" "$F" && bad "the mark is not repeated" || ok "the mark is not repeated"
pr --check; expect_rc "--check: up to date" 0 "$?"
sed -i.bak 's/^- \[ \] T-2 r2#1/- [x] T-2 r2#1/' docs/tasks/T-2.follow-ups/dev.md
pr --check; expect_rc "--check: a closed line makes it stale" 1 "$?"
pr; grep -q "N+1" "$F" && bad "rebuilt without the closed line" || ok "rebuilt without the closed line"
pr --stdout; grep -q "2 item(s)" "$TMP/out" && ok "--stdout prints the list" || bad "--stdout" "$(cat "$TMP/out")"
rm -rf docs/tasks/*.follow-ups; pr; grep -q "Nothing is waiting." "$F" && ok "no marked line: nothing is waiting" || bad "empty list" "$(cat "$F")"
pr --bogus; expect_rc "an unknown argument exits 2" 2 "$?"
finish
