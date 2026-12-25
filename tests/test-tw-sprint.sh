#!/usr/bin/env bash
# Regression: scripts/tw-sprint.py - what can go into the autonomous queue, and that the
# label is set only on request, on a candidate, with nothing left unpushed.
. "$(dirname "$0")/lib.sh"
echo "tw-sprint"
S="$KIT/scripts/tw-sprint.py"
p="$TMP/proj"; mkdir -p "$p/docs/tasks" "$TMP/bin"; cd "$p" || exit 1
git init -q -b main .
mk() {  # id status blocked_on depends_on seam acceptance
  printf -- '---\nid: %s\ntitle: task %s\ntype: bug\nstatus: %s\npriority: P2\ndeploys: false\nsurface: none\ndepends_on: [%s]\nblocked_on: "%s"\nanalysis:\n  seam: "%s"\n---\n\n## Acceptance\n- [ ] %s\n' \
    "$1" "$1" "$2" "$4" "$3" "$5" "$6" > "docs/tasks/$1.md"
}
mk T-1 TODO "" "" "app/a.py" "works"
mk T-2 TODO "" "" "app/a.py" "works"
mk T-3 TODO "" "T-1" "app/b.py" "works"
mk T-4 BLOCKED "a key" "" "" "works"
mk T-5 TODO "OQ-01" "" "" "works"
mk T-6 DONE "" "" "" "works"
mk T-7 TODO "" "" "" "checked on a real device"
mk T-8 TODO "" "" "" "queued already"
mk T-9 TODO "" "" "app/c.py" "has an Issue without the label"
ready T-1 T-9
mkdir -p docs/tasks/T-6.follow-ups
printf -- '- [ ] T-6 r1#1 Medium docs-drift: stale text (a.md)\n- [ ] T-6 r1#2 Medium naming: linked (b.py) -> T-1\n- [ ] T-6 r1#3 Low style: nit (c.py)\n- [x] T-6 r1#4 Low style: fixed (d.py)\n- [ ] T-6 v1 mutant 03-log: changed a log\n' > docs/tasks/T-6.follow-ups/r1.md
printf '| ID | Q | Status |\n|---|---|---|\n| OQ-01 | q | open |\n' > docs/open-questions.md
git add -A; git -c user.name=t -c user.email=t@t commit -qm init
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git remote add origin https://github.com/acme/widget.git
cat > "$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
case "$1 $2" in
  "issue list")
    if [ -n "${GH_ACTIVE:-}" ]; then echo '[{"number":8,"title":"T-8: queued","labels":[{"name":"teamwright"}],"url":"u8","comments":[]},{"number":9,"title":"T-9: open","labels":[],"url":"u9","comments":[]}]'
    else echo '[{"number":9,"title":"T-9: open","labels":[],"url":"u9","comments":[]}]'; fi ;;
  "pr list") if [ -n "${GH_PR:-}" ]; then echo '[{"number":5,"title":"T-1: done","headRefName":"task/T-1","url":"p5"}]'; else echo '[]'; fi ;;
  "run list") echo '[]' ;;
  *) echo "https://github.com/acme/widget/issues/99" ;;
esac
SH
chmod +x "$TMP/bin/gh"
export TW_GH="$TMP/bin/gh" GH_LOG="$TMP/gh.log"; : > "$GH_LOG"
q() { python3 "$S" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
c() { q "next(x for x in d['candidates'] if x['id']=='$1')$2"; }

export GH_ACTIVE=1
expect_rc "the current sprint is reported" "True T-8" "$(q 'str(d["current_sprint"]["active"]) + " " + d["current_sprint"]["issues"][0]["task"]')"
python3 "$S" issues T-1 --start --project . >/dev/null 2>&1; rc=$?
expect_rc "an unfinished sprint refuses a new start" 3 "$rc"
python3 "$S" issues T-1 --project . >/dev/null 2>&1; rc=$?
expect_rc "an unfinished sprint refuses Issues without a label too" 3 "$rc"
grep -q "issue create\|issue edit" "$GH_LOG" && bad "nothing written while a sprint runs" "$(cat "$GH_LOG")" || ok "nothing written while a sprint runs"
: > "$GH_LOG"; python3 "$S" issues T-1 --start --add-to-current --project . >/dev/null
grep -q "issue create.*--label teamwright" "$GH_LOG" && ok "--add-to-current adds on the owner's decision" || bad "add to current" "$(cat "$GH_LOG")"
python3 "$S" --project . | grep -q "current sprint is not finished" && ok "the human output says it first" || bad "human output" ""
expect_rc "candidates: open, unblocked, not queued" "T-1 T-2 T-3 T-7 T-9" "$(q '" ".join(x["id"] for x in d["candidates"])')"
expect_rc "excluded with a reason" "T-4 T-5 T-8" "$(q '" ".join(x["id"] for x in d["excluded"])')"
expect_rc "the unanswered question is named" "blocked_on: OQ-01" "$(q 'next(x["reason"] for x in d["excluded"] if x["id"]=="T-5")')"
expect_rc "seams that share a path overlap" "['T-2']" "$(c T-1 "['overlaps']")"
expect_rc "an open dependency is shown" "['T-1']" "$(c T-3 "['waits_for']")"
expect_rc "a seam with no path is not reported as an overlap" "[]" "$(c T-7 "['overlaps']")"
c T-7 "['risks']" | grep -q "person, a device" && ok "a device in the acceptance is a risk" || bad "device risk" "$(c T-7 "['risks']")"

unset GH_ACTIVE
export GH_PR=1
python3 "$S" issues T-1 --project . >/dev/null 2>&1; rc=$?
expect_rc "an open task pull request keeps the sprint open" 3 "$rc"
unset GH_PR
: > "$GH_LOG"; python3 "$S" issues T-1 --project . >/dev/null
grep -q "issue create" "$GH_LOG" && ok "issues creates the Issue" || bad "issues create" "$(cat "$GH_LOG")"
grep -q -e "--label" -e "--add-label" "$GH_LOG" && bad "no label without --start" "$(cat "$GH_LOG")" || ok "no label without --start"
: > "$GH_LOG"; python3 "$S" issues T-1 --start --project . >/dev/null
grep -q "issue create.*--label teamwright" "$GH_LOG" && ok "--start labels a new Issue" || bad "--start new" "$(cat "$GH_LOG")"
: > "$GH_LOG"; python3 "$S" issues T-9 --start --project . >/dev/null
grep -q "issue edit 9 --add-label teamwright" "$GH_LOG" && ok "--start labels the open Issue, no duplicate" || bad "--start existing" "$(cat "$GH_LOG")"
: > "$GH_LOG"; python3 "$S" issues T-4 --start --project . >/dev/null 2>&1; rc=$?
expect_rc "an excluded task is refused" 2 "$rc"
grep -q "issue create\|issue edit" "$GH_LOG" && bad "nothing written for a refused task" "$(cat "$GH_LOG")" || ok "nothing written for a refused task"

printf x > extra; git add extra; git -c user.name=t -c user.email=t@t commit -qm local
q '" ".join(d["warnings"])' | grep -q "not on origin/main" && ok "unpushed commits warn" || bad "unpushed warn" "$(q 'd["warnings"]')"
: > "$GH_LOG"; python3 "$S" issues T-1 --start --project . >/dev/null 2>&1; rc=$?
expect_rc "--start refuses unpushed commits" 2 "$rc"

export TW_GH="$TMP/bin/no-such-gh"
python3 "$S" issues T-1 --project . >/dev/null 2>&1; rc=$?
expect_rc "without GitHub nothing is created" 2 "$rc"
q '" ".join(d["warnings"])' | grep -q "GitHub not checked" && ok "not checked is said" || bad "not checked" ""
fq() { TW_GH="$TMP/bin/gh" python3 "$S" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin)['follow_ups']; print($1)"; }
expect_rc "open follow-ups are counted from the task's own record" "4" "$(fq 'd["open_items"]')"
expect_rc "a Medium line with no task needs one; linked, Low and mutant lines do not" "T-6 r1#1 Medium docs-drift: stale text (a.md)" "$(fq '" ".join(i["text"] for i in d["needs_task"])')"
FU="$TMP/fu"; mkdir -p "$FU/T-1.follow-ups" "$FU/T-2.follow-ups"
printf -- '---\nid: T-1\nstatus: IN_PROGRESS\n---\n\n## Follow-ups\n\n- [ ] T-1 old Medium naming: from a section (s.py)\n\n## Next\n\n- [ ] not a follow-up\n' > "$FU/T-1.md"
printf -- '---\nid: T-2\nstatus: TODO\nclass: from-follow-up\n---\n' > "$FU/T-2.md"
printf -- '---\nid: T-3\nstatus: TODO\nclass: review-follow-up\n---\n- [ ] T-9 r1#1 Medium naming: already in a task (a.py)\n' > "$FU/T-3.md"
printf -- '---\nid: T-4\nstatus: DONE\n---\n' > "$FU/T-4.md"
printf -- '- [ ] T-1 r1#1 Medium a: live link (a) -> T-2\n- [ ] T-1 r1#2 High b: done link (b) -> T-4\n- [ ] T-1 r1#3 Medium c: no such task (c) -> T-99\n- [ ] T-1 r1#4 medium d: lower case (d)\n- [ ] T-1 v1 mutant High-branch: changed a branch\n- [x] T-1 r1#5 Medium e: closed — closed: not a bug\n' > "$FU/T-1.follow-ups/r1.md"
printf -- '- [ ] T-2 r1#1 High f: follow-up of a follow-up (f)\n' > "$FU/T-2.follow-ups/r1.md"
fu() { PYTHONDONTWRITEBYTECODE=1 python3 -c "import sys; sys.path.insert(0, '$HOOKS'); import _task; r=_task.follow_ups('$FU'); print($1)"; }
expect_rc "a done link closes the line, closed and non-section lines are not counted" "7" "$(fu 'len(r)')"
expect_rc "only undecided Medium or higher need a decision" "no such task|lower case|from a section" "$(fu '"|".join(i["text"].split(":")[1].split("(")[0].strip() for i in r if i["needs_task"])')"
expect_rc "a mutant line has no severity" "None" "$(fu '[i["severity"] for i in r if "mutant" in i["text"]][0]')"
expect_rc "a link to no task is marked" "1" "$(fu 'sum(i["link_broken"] for i in r)')"

# user-value groups and backlog facts per candidate (#38, #26)
V="$TMP/value"; mkdir -p "$V/docs/tasks" "$V/.teamwright" "$V/web" "$V/tests"; cd "$V" || exit 1; git init -q -b main .
printf 'version: 1\nmode: gate-first\nareas:\n  - name: web\n    source_dirs: [web]\n' > .teamwright/config.yml
vk() {  # id type class design_ref seam title [body]
  printf -- '---\nid: %s\ntitle: %s\ntype: %s\nstatus: TODO\npriority: P2\ndeploys: false\nsurface: none\nclass: "%s"\ndesign_ref: "%s"\ndepends_on: []\nanalysis:\n  seam: "%s"\n---\n\n## Acceptance\n- [ ] %s\n' \
    "$1" "$6" "$2" "$3" "$4" "$5" "${7:-works}" > "docs/tasks/$1.md"
}
vk T-1 feature "" "specs/001-export/spec.md#csv" "web/a.py" "export to csv"
vk T-2 feature "" "" "web/b.py" "list view" "FR-03 shown"
vk T-3 feature "" "" "web/c.py" "dark mode"
vk T-4 chore "" "" "web/d.py" "bump deps"
vk T-5 bug from-follow-up "" "web/e.py" "review leftovers"
vk T-6 bug "" "" "tests/test_x.py" "x is checked"
vk T-7 feature "" "" "" "fix flaky upload test"
vk T-8 feature "" "" "web/f.py" "sign in" "checked on a real phone"
vk T-9 feature "" "" "web/g.py" "share"
vk T-11 feature "" "" ".github/workflows/ci.yml" "faster pipeline"
printf -- '---\nid: T-10\ntitle: needs T-6\ntype: feature\nstatus: TODO\npriority: P1\ndeploys: false\nsurface: none\ndepends_on: [T-6]\nanalysis:\n  seam: "web/h.py"\n---\n' > docs/tasks/T-10.md
touch web/a.py web/b.py web/c.py web/d.py web/e.py web/f.py web/h.py tests/test_x.py
git add -A; git commit -qm init; git commit -q --allow-empty -m "fix(T-9): shared already"
vq() { TW_GH="$TMP/bin/no-such-gh" python3 "$S" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
vv() { vq "' '.join((lambda v: (v['kind'], v['group']))(next(c for c in d['candidates'] if c['id']=='$1')['value']))"; }
expect_rc "design_ref: a feature grouped by its spec" "feature specs/001-export/spec.md" "$(vv T-1)"
expect_rc "FR-NN in the record: a feature grouped by it" "feature FR-03" "$(vv T-2)"
expect_rc "only an area: a feature grouped by the area" "feature area web" "$(vv T-3)"
expect_rc "type chore: invisible" "invisible invisible" "$(vv T-4)"
expect_rc "class from-follow-up: invisible" "invisible invisible" "$(vv T-5)"
expect_rc "a seam only in tests: invisible" "invisible invisible" "$(vv T-6)"
expect_rc "a seam only in .github: invisible (the dot is kept)" "invisible invisible" "$(vv T-11)"
expect_rc "no seam, a test in the title: invisible" "invisible invisible" "$(vv T-7)"
expect_rc "a device in the acceptance: owner" "owner owner checks" "$(vv T-8)"
expect_rc "every value has a reason" "True" "$(vq 'all(c["value"]["reason"] for c in d["candidates"])')"
expect_rc "an invisible task that unblocks another is an accelerator" "['T-6']" \
  "$(vq 'next(g for g in d["value_groups"] if g["kind"]=="invisible")["accelerators"]')"
expect_rc "groups: features first, invisible, then owner" "feature invisible owner" \
  "$(vq '" ".join(dict.fromkeys(g["kind"] for g in d["value_groups"]))')"
expect_rc "a backlog finding is shown on the candidate" "['possibly-done', 'missing-path']" \
  "$(vq '[f["kind"] for f in next(c for c in d["candidates"] if c["id"]=="T-9")["groom"]]')"
vq '" ".join(d["warnings"])' | grep -q "backlog findings (tw-groom.py): T-6, T-9" && ok "flagged candidates are a warning, not an exclusion" \
  || bad "flagged candidates are a warning" "$(vq 'd["warnings"]')"
cd "$KIT" || exit 1
finish
