#!/usr/bin/env bash
# Regression: scripts/tw-groom.py - facts about the open backlog before a sprint (#26, #38):
# each finding kind on its own record, plan stages the records do not cover, read-only.
. "$(dirname "$0")/lib.sh"
echo "tw-groom"
G="$KIT/scripts/tw-groom.py"
mk() {  # mk ID STATUS [key: value lines...]
  local id="$1" st="$2"; shift 2
  mkdir -p docs/tasks
  { echo "---"; echo "id: $id"; echo "title: task $id"; echo "type: feature"; echo "status: $st"
    echo "priority: P2"; echo "deploys: false"; echo "surface: none"
    for l in "$@"; do echo "$l"; done; echo "---"; echo; echo "## Context"; echo; echo body; } > "docs/tasks/$id.md"
}
kinds() { python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted({f['kind'] for r in d['records'] if r['id']=='$1' for f in r['findings']}))"; }
stage() { python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(f['kind'] for s in d['stages'] if s['stage'].startswith('$1') for f in s['findings']))"; }

mkdir -p "$TMP/empty" && cd "$TMP/empty" || exit 1
python3 "$G" --project . >/dev/null 2>&1; expect_rc "no docs/tasks: exit 2" 2 "$?"

p="$TMP/proj"; mkdir -p "$p/app" "$p/docs" "$p/.teamwright"; cd "$p" || exit 1
git init -q -b main .
echo a > app/a.py; echo b > app/b.py
printf '| ID | Question | Status |\n|---|---|---|\n| OQ-01 | q | answered |\n| OQ-02 | q | open |\n' > docs/open-questions.md
mk T-1 TODO 'analysis:' '  seam: "app/a.py"'                     # possibly done
mk T-2 TODO 'analysis:' '  seam: "app/b.py"'                     # seam changed
mk T-3 TODO 'analysis:' '  seam: "app/gone.py"'                  # missing path
mk T-4 TODO                                                      # no seam
mk T-5 BLOCKED 'blocked_on: "OQ-01, T-9"' 'analysis:' '  seam: "app/c.py"'   # settled
mk T-6 TODO 'blocked_on: "OQ-02"' 'analysis:' '  seam: "app/d.py"'          # not settled
mk T-7 TODO 'priority: P3' 'analysis:' '  seam: "app/e.py"'      # inherits P1 from T-8
mk T-8 TODO 'priority: P1' 'depends_on: [T-7]' 'analysis:' '  seam: "app/f.py"'
mk T-9 DONE
mk T-10 DEFERRED 'absorbed_by: T-9'                               # absorbed-done
mk T-11 TODO 'type: chore' 'class: from-follow-up' 'analysis:' '  seam: "app/g.py"'
for i in $(seq 1 11); do echo "- [ ] item $i" >> docs/tasks/T-11.md; done  # too large
mk T-12 TODO 'class: input-parsing' 'analysis:' '  seam: "app/h.py"'
mk T-13 TODO 'class: input-parsing' 'analysis:' '  seam: "app/h.py"'    # duplicate of T-12
mk T-14 TODO 'analysis:' '  seam: "app/i.py"'
printf -- '- see `app/a.py:12` and `docs/nowhere.md:3` and `https://x.example/a/b`\n- return `application/json`, rebase on `origin/main`, add `app/new_export.py`\n' >> docs/tasks/T-14.md
mk T-15 TODO 'analysis:' '  seam: ".github/workflows/ci.yml"'   # a dotfile seam that exists
mkdir -p .github/workflows; echo on > .github/workflows/ci.yml
touch app/c.py app/d.py app/e.py app/f.py app/g.py app/h.py app/i.py
cat > docs/plan.md <<'MD'
# Plan

## Stages

| Stage | Scope (FR-NN) | Done when | Target date | Status |
|---|---|---|---|---|
| 0 — Skeleton | FR-01, FR-02 | runs | 2026-01-01 | not started |
| 1 — Export | FR-03 | csv works | 2026-02-01 | not started |
| 2 — Release | FR-04 | shipped, README | 2026-03-01 | not started |
MD
printf '\nFR-01\n' >> docs/tasks/T-9.md
git add -A; git commit -qm init
echo "# T-1 done here" >> app/a.py; git commit -qam "fix(T-1): the thing"
echo more >> app/b.py; git commit -qam "refactor b"
git commit -q --allow-empty -m "chore: T-10x is another id, T-12 named only in passing"

expect_rc "a commit naming the task after its record: possibly done (its seam changed too)" "['possibly-done', 'seam-changed']" "$(kinds T-1)"
expect_rc "its seam changed after the record" "['seam-changed']" "$(kinds T-2)"
expect_rc "a seam path that does not exist" "['missing-path']" "$(kinds T-3)"
expect_rc "TODO with no seam" "['no-seam']" "$(kinds T-4)"
expect_rc "BLOCKED on an answered question and a DONE task: settled" "['settled']" "$(kinds T-5)"
expect_rc "blocked_on an open question: not settled" "[]" "$(kinds T-6)"
expect_rc "a P3 prerequisite of a P1 task" "['inherits-priority']" "$(kinds T-7)"
expect_rc "DEFERRED whose absorbed_by is DONE" "['absorbed-done']" "$(kinds T-10)"
expect_rc "a from-follow-up task over the size limit" "['too-large']" "$(kinds T-11)"
expect_rc "same class and the same seam: duplicate" "['duplicate', 'possibly-done']" "$(kinds T-12)"
expect_rc "a dotfile seam keeps its dot: it exists" "[]" "$(kinds T-15)"
expect_rc "a Context path with a line reference that is gone; a MIME type, a branch, a file to create and a URL are not checked" \
  "['docs/nowhere.md']" "$(python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print([f['evidence'] for r in d['records'] if r['id']=='T-14' for f in r['findings'] if f['kind']=='missing-path'][0])")"
expect_rc "an id inside a longer id is not a mention" "[]" \
  "$(python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print([f for r in d['records'] if r['id']=='T-10' for f in r['findings'] if f['kind']=='possibly-done'])")"
expect_rc "a stage with its FR named by a DONE task, plan still 'not started'" "['frs-without-tasks', 'plan-status-stale']" "$(stage 0)"
expect_rc "a stage no task names" "['stage-empty']" "$(stage 1)"
expect_rc "a release stage no task names" "['release-stage-empty']" "$(stage 2)"
python3 "$G" --project . --json --old-days 0 | python3 -c 'import json,sys; d=json.load(sys.stdin); assert any(f["kind"]=="old" for r in d["records"] for f in r["findings"])' \
  && ok "--old-days: an unchanged record is old" || bad "--old-days: an unchanged record is old"
printf '{"milestone": {"name": "m1", "stages": ["0 — Skeleton", "Beta"]}}\n' > .teamwright/progress.json
expect_rc "a milestone stage that is not in the plan" "['milestone-stage-missing']" \
  "$(python3 "$G" --project . --json | python3 -c 'import json,sys; print([f["kind"] for f in json.load(sys.stdin)["milestone"]])')"
echo "edited" >> docs/tasks/T-4.md
expect_rc "an uncommitted edit of the record is not old" "[]" \
  "$(python3 "$G" --project . --json --old-days 0 | python3 -c "import json,sys; d=json.load(sys.stdin); print([f for r in d['records'] if r['id']=='T-4' for f in r['findings'] if f['kind']=='old'])")"
git checkout -q docs/tasks/T-4.md
echo more >> .github/workflows/ci.yml; git commit -qam "ci tweak"
expect_rc "a dotfile seam that changed: seam-changed" "['seam-changed']" "$(kinds T-15)"
git clone -q --depth 1 "file://$p" "$TMP/shallow" 2>/dev/null
expect_rc "a shallow clone is said" "1" \
  "$(python3 "$G" --project "$TMP/shallow" --json | python3 -c 'import json,sys; print(len([w for w in json.load(sys.stdin)["warnings"] if "shallow" in w]))')"
before="$(git status --porcelain)"
python3 "$G" --project . | grep -q "^open tasks: " && ok "human output" || bad "human output"
expect_rc "read-only: the tree is unchanged" "$before" "$(git status --porcelain)"

# ---- what is left on each open task, and the check of proposals (#109) ----
q="$TMP/left"; mkdir -p "$q/app" "$q/docs" "$q/.teamwright"; cd "$q" || exit 1
git init -q -b main .
printf 'l1\nl2\nl3\n' > app/a.py; echo b > app/b.py
printf '| # | Date | Task | Question | Was | Decided | Why | Proposed by | Decided by |\n|---|---|---|---|---|---|---|---|---|\n| 1 | d | T-7 | q | w | **drop** | y | agent | owner |\n' > docs/decisions.md
mk T-1 TODO 'analysis:' '  seam: "app/a.py"'
printf '\n## Acceptance\n\n- [x] first\n- [ ] second\n- [ ] Failure branch: third\n\n## Tests\n\n- [ ] not acceptance\n' >> docs/tasks/T-1.md
mk T-2 CODE_COMPLETE; printf '\n## Acceptance\n\n- [x] only\n' >> docs/tasks/T-2.md
mkdir -p docs/tasks/T-2.follow-ups; printf -- '- [ ] T-2 r1#1 Low naming: rename x (app/a.py)\n- [x] T-2 r1#2 Low y - closed: no\n' > docs/tasks/T-2.follow-ups/r1.md
mk T-3 BLOCKED; printf '\n## Acceptance\n\n- [x] a\n- [x] b\n' >> docs/tasks/T-3.md
mk T-4 TODO 'depends_on: [T-1, T-7]'; printf '\n## Acceptance\n\n- [ ] x\n' >> docs/tasks/T-4.md
mk T-5 TODO; mk T-6 TODO 'absorbed_by: T-5'
mk T-7 DEFERRED 'dropped: "decisions.md #1"'; mk T-8 DEFERRED 'dropped: "decisions.md #9"'; mk T-9 DONE
printf '# Plan\n\n## Stages\n\n| Stage | Scope (FR-NN) | Done when | Target date | Status |\n|---|---|---|---|---|\n| 0 — A | FR-01 | runs | x | in work |\n' > docs/plan.md
printf '\nFR-01\n' >> docs/tasks/T-7.md
git add -A; git commit -qm init; HEAD="$(git rev-parse --short HEAD)"
left() { python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); r=[x for x in d['remaining'] if x['id']=='$1'][0]; print($2)"; }
expect_rc "partly done: the open Acceptance items, with their numbers" "[(2, 'second'), (3, 'Failure branch: third')] 3 False" \
  "$(left T-1 "[(i['n'], i['text']) for i in r['acceptance_open']], r['acceptance_total'], r['nothing_left']")"
expect_rc "an open follow-up is left, a closed one is not" "1 False" "$(left T-2 "len(r['follow_ups_open']), r['nothing_left']")"
expect_rc "nothing left" "True" "$(left T-3 "r['nothing_left']")"
expect_rc "nothing left is a finding on a task not yet finished" "['nothing-left']" "$(kinds T-3 | sed "s/, 'settled'//")"
expect_rc "no Acceptance items: not 'nothing left'" "0 False" "$(left T-5 "r['acceptance_total'], r['nothing_left']")"
expect_rc "unfinished dependencies, the dropped one apart" "['T-1'] ['T-7']" "$(left T-4 "r['depends_open'], r['depends_deferred']")"
expect_rc "a task that waits for a DEFERRED one never gets ready" "['depends-on-deferred', 'no-seam']" "$(kinds T-4)"
expect_rc "dropped with the owner's decision on record" "[]" "$(kinds T-7)"
expect_rc "dropped with no such decision" "['dropped-no-decision']" "$(kinds T-8)"
expect_rc "an FR named only by a dropped task is not covered" "['stage-empty']" "$(stage 0)"
check() { python3 "$G" --project . --check - --json; }
row() { python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
# P1 [ITEM REF]... : T-1 proposed as done (arguments, not JSON in "$(...)": bash 3.2 mangles nested quotes)
P1() { python3 -c 'import json,sys; a=sys.argv[1:]; print(json.dumps([{"id": "T-1", "action": "done", "reason": "r", "evidence": [{"item": int(n), "ref": r} for n, r in zip(a[::2], a[1::2])]}]))' "$@"; }
expect_rc "done with evidence for every item: accepted, a second check is owed" "[('done', True)] []" \
  "$(P1 1 "$HEAD" 2 "app/a.py:2" 3 "T-9" | check | row "[(p['action'], p['second_check']) for p in d['proposals']], d['refused']")"
expect_rc "done with an item unproven: narrow, naming it" "[('narrow', [3])]" \
  "$(P1 1 "$HEAD" 2 "app/a.py:2" | check | row "[(p['action'], p['items_left']) for p in d['proposals']]")"
expect_rc "done with no Acceptance to prove: a question for the owner" "['ask']" \
  "$(printf '[{"id": "T-5", "action": "done", "reason": "r", "evidence": [{"ref": "%s"}]}]' "$HEAD" | check | row "[p['action'] for p in d['proposals']]")"
for ref in deadbeef1 app/none.py:1 app/a.py:99 T-404 ../outside; do
  expect_rc "evidence that does not exist ($ref): refused" "0 1" "$(P1 1 "$ref" | check | row "len(d['proposals']), len(d['refused'])")"
done
expect_rc "a commit that is not in this branch: refused" "1" \
  "$(P1 1 "$(git commit-tree "HEAD^{tree}" -m side)" | check | row "len(d['refused'])")"
expect_rc "a duplicate loop: both refused" "[] ['T-1', 'T-2']" \
  "$(echo '[{"id": "T-1", "action": "duplicate", "target": "T-2", "reason": "r"}, {"id": "T-2", "action": "duplicate", "target": "T-1", "reason": "r"}]' | check | row "d['proposals'], [x['id'] for x in d['refused']]")"
expect_rc "a loop through a record's absorbed_by: refused" "1" \
  "$(echo '[{"id": "T-5", "action": "absorbed", "target": "T-6", "reason": "r"}]' | check | row "len(d['refused'])")"
expect_rc "a target that is dropped, missing or the task itself: refused" "3" \
  "$(echo '[{"id": "T-1", "action": "duplicate", "target": "T-7"}, {"id": "T-2", "action": "absorbed", "target": "T-404"}, {"id": "T-3", "action": "duplicate", "target": "T-3"}]' | check | row "len(d['refused'])")"
expect_rc "drop: the dependents are named, no second check" "[(['T-4'], False)]" \
  "$(echo '[{"id": "T-1", "action": "drop", "reason": "r"}]' | check | row "[(p['dependents'], p['second_check']) for p in d['proposals']]")"
expect_rc "a closed or unknown task, an unknown action, two proposals for one task: refused" "5" \
  "$(echo '[{"id": "T-9", "action": "drop"}, {"id": "T-404", "action": "drop"}, {"id": "T-1", "action": "tidy"}, {"id": "T-2", "action": "drop"}, {"id": "T-2", "action": "keep"}]' | check | row "len(d['refused'])")"
echo 'not json' | check > /dev/null 2>&1; expect_rc "proposals that are not JSON: exit 2" 2 "$?"
# a dismissed proposal stays away until the record or its seam changes
drop1() { echo '[{"id": "T-1", "action": "drop", "reason": "r"}]' | check; }
drop1 | row "json.dumps(d['proposals'][0]['dismiss_line'])" | python3 -c 'import json,sys; print(json.loads(sys.stdin.read()))' > docs/tasks/_groom-dismissed.jsonl
expect_rc "dismissed: not proposed again" "[] ['T-1']" "$(drop1 | row "d['proposals'], [x['id'] for x in d['dismissed']]")"
expect_rc "dismissed: another action on the task still is" "1" "$(echo '[{"id": "T-1", "action": "duplicate", "target": "T-2"}]' | check | row "len(d['proposals'])")"
expect_rc "dismissed: the facts name it" "['drop']" "$(left T-1 "r['dismissed']")"
echo z >> app/a.py; expect_rc "its seam changed: proposed again" "1" "$(drop1 | row "len(d['proposals'])")"; git checkout -q app/a.py
expect_rc "the seam is back: dismissed" "0" "$(drop1 | row "len(d['proposals'])")"
echo note >> docs/tasks/T-1.md; expect_rc "its record changed: proposed again" "1" "$(drop1 | row "len(d['proposals'])")"; git checkout -q docs/tasks/T-1.md
before="$(git status --porcelain)"; drop1 > /dev/null
expect_rc "--check writes nothing" "$before" "$(git status --porcelain)"

# ---- requirements (#119) ----
w="$TMP/reqs"; mkdir -p "$w/docs" "$w/.teamwright" "$w/specs/001-x"; cd "$w" || exit 1
git init -q -b main .
export GIT_AUTHOR_DATE="2026-01-01T00:00:00Z" GIT_COMMITTER_DATE="2026-01-01T00:00:00Z"
cat > docs/requirements.md <<'MD'
# Requirements

## 2. First release: goal

FR-02 matters most.

## 4. Functional requirements

<!-- FR-90 in a comment
Retired:
-->

| ID | Requirement (EARS) | Acceptance |
|---|---|---|
| FR-01 | When asked, the system shall export (see FR-02) | csv |
| FR-02 | When asked, the system shall import | csv |
| FR-03 | When asked, the system shall sync, OQ-01 | x |
| FR-04 | When asked, the system shall fax | x |
| FR-05 | When asked, the system shall print | x |
| FR-06 | When asked, the system shall beep | x |

After release:
- FR-07 later

Retired:
- FR-05 - decisions.md #1, replaced by FR-01
- FR-06 - nobody wants it

## 5. Non-functional requirements

| NFR-01 | fast |
MD
printf '| ID | Question | Status |\n|---|---|---|\n| OQ-01 | q | open |\n' > docs/open-questions.md
printf '| # | Date | Task | Question | Was | Decided | Why | Proposed by | Decided by |\n|---|---|---|---|---|---|---|---|---|\n| 1 | d | - | FR-05, FR-04 | w | **retire** | y | agent | owner |\n' > docs/decisions.md
echo 'FR-101 of this spec' > specs/001-x/spec.md
mk T-1 DONE; echo FR-01 >> docs/tasks/T-1.md
mk T-2 DONE; printf 'FR-02\n\n## Tests\n\ntest_import\n' >> docs/tasks/T-2.md
mk T-3 DEFERRED 'dropped: "decisions.md #1"'; echo FR-03 >> docs/tasks/T-3.md
mk T-4 TODO; echo "FR-05 FR-101" >> docs/tasks/T-4.md
mk T-5 TODO; echo FR-99 >> docs/tasks/T-5.md
printf '# Plan\n\n## Stages\n\n| Stage | Scope (FR-NN) | Done when | Target date | Status |\n|---|---|---|---|---|\n| 0 — A | FR-02, FR-05 | runs | x | in work |\n| 1 — B | FR-06 | runs | x | in work |\n' > docs/plan.md
git add -A; git commit -qm init
export GIT_AUTHOR_DATE="2026-02-01T00:00:00Z" GIT_COMMITTER_DATE="2026-02-01T00:00:00Z"
echo '| 2 | d | - | FR-04 | w | **no fax** | y | agent | owner |' >> docs/decisions.md; git commit -qam "docs: decision"
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
# the records are months old here: `old` is not what these cases are about
kinds_now() { kinds "$1" | sed "s/, .old.//"; }
fr() { python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print([f['kind'] for r in d['requirements'] if r['id']=='$1' for f in r['findings']])"; }
expect_rc "a finished task with no test and no verify record" "['fr-unverified']" "$(fr FR-01)"
expect_rc "a finished task with tests: no finding" "[]" "$(fr FR-02)"
expect_rc "only a dropped task, and an open question" "['fr-no-task', 'fr-open-question']" "$(fr FR-03)"
expect_rc "no task; the later decision counts, the one of the same day does not" "fr-no-task fr-decided-since decisions.md #2" \
  "$(python3 "$G" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); f=[r for r in d['requirements'] if r['id']=='FR-04'][0]['findings']; print(*[x['kind'] for x in f], *f[-1]['evidence'])")"
expect_rc "after the release: no task is expected" "[]" "$(fr FR-07)"
expect_rc "retired with no decision on record" "['retired-no-decision']" "$(fr FR-06)"
expect_rc "retired on record, NFR, a comment: not listed" "FR-01 FR-02 FR-03 FR-04 FR-06 FR-07" \
  "$(python3 "$G" --project . --json | python3 -c "import json,sys; print(*[r['id'] for r in json.load(sys.stdin)['requirements']])")"
expect_rc "an open task names a retired FR; an id of a spec is known" "['names-retired-fr', 'no-seam']" "$(kinds_now T-4)"
expect_rc "an FR nobody defines" "['names-unknown-fr', 'no-seam']" "$(kinds_now T-5)"
expect_rc "a stage whose only FR is retired is not an empty stage" "[]" "$(stage 1)"
expect_rc "a retired FR is not a stage's missing one" "[]" "$(stage 0)"
expect_rc "the first release counts neither list" "['FR-01', 'FR-02', 'FR-03', 'FR-04']" \
  "$(python3 -c 'import importlib.util as u,sys; s=u.spec_from_file_location("n",sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m); print(m.first_release_fr("."))' "$KIT/scripts/tw-next.py")"
expect_rc "progress leaves the retired FR out of the stage" "['FR-02'] []" \
  "$(python3 "$KIT/scripts/tw-progress.py" --project . --json | python3 -c "import json,sys; print(*[s['frs'] for s in json.load(sys.stdin)['by_stage']])")"
expect_rc "a stage whose requirements are all retired is not the current one for ever" "None" \
  "$(python3 "$KIT/scripts/tw-progress.py" --project . --json | python3 -c "import json,sys; print(json.load(sys.stdin)['current_stage'])")"
expect_rc "tw-req says it is retired" "- FR-05 - decisions.md #1, replaced by FR-01||" \
  "$(python3 "$KIT/template/scripts/tw-req" --project . --json FR-05 FR-01 FR-07 | python3 -c 'import json,sys; print("|".join(r["retired"] for r in json.load(sys.stdin)))')"
F1() { python3 -c 'import json,sys; a=sys.argv[1:]; print(json.dumps([{"id": a[0], "action": a[1], "reason": "r", "evidence": [{"ref": x} for x in a[2:]]}]))' "$@"; }
expect_rc "retire with a decision: to the owner, with the tasks that name it" "retire [] False" "$(F1 FR-04 retire "decisions.md #2" | check | row "d['proposals'][0]['action'], d['proposals'][0]['dependents'], d['proposals'][0]['second_check']" | tr -d "(),'")"
expect_rc "retire with nothing on record: a question" "['ask']" "$(F1 FR-04 retire | check | row "[p['action'] for p in d['proposals']]")"
for a in "FR-04 retire decisions.md_#9" "FR-04 retire FR-88" "FR-88 retire" "FR-05 retire" "FR-04 done" "FR-07 after-release"; do
  # shellcheck disable=SC2086
  set -- $a; expect_rc "refused: $a" "0 1" "$(F1 "$1" "$2" ${3:+"$(printf '%s' "$3" | tr _ ' ')"} | check | row "len(d['proposals']), len(d['refused'])" | tr -d '(),')"
done
F1 FR-04 retire "decisions.md #2" | check | python3 -c 'import json,sys; print(json.load(sys.stdin)["proposals"][0]["dismiss_line"])' > docs/tasks/_groom-dismissed.jsonl
expect_rc "dismissed: not proposed again" "0 1" "$(F1 FR-04 retire "decisions.md #2" | check | row "len(d['proposals']), len(d['dismissed'])" | tr -d '(),')"
sedi 's/shall fax/shall fax twice/' docs/requirements.md
expect_rc "the requirement changed: proposed again" "1" "$(F1 FR-04 retire "decisions.md #2" | check | row "len(d['proposals'])")"
git checkout -q docs/requirements.md; before="$(git status --porcelain)"; python3 "$G" --project . >/dev/null
expect_rc "the requirement facts write nothing" "$before" "$(git status --porcelain)"
git rm -q docs/requirements.md
python3 "$G" --project . | grep -q "no docs/requirements.md: requirements not checked" && ok "no requirements: said in one line" || bad "no requirements: said in one line"
expect_rc "no requirements: the tasks are groomed as before" "None ['no-seam']" "$(python3 "$G" --project . --json | row "d['requirements']") $(kinds_now T-5)"
cd "$KIT" || exit 1

finish
