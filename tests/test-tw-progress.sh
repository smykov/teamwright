#!/usr/bin/env bash
# Regression: scripts/tw-progress.py - the /teamwright:progress report. Counts come from the
# records, the plan and the adaptation file; areas never guessed; the router decides "next".
. "$(dirname "$0")/lib.sh"
echo "tw-progress"
PROG="$KIT/scripts/tw-progress.py"

mk() {  # mk ID STATUS [key: value lines...]
  local id="$1" st="$2"; shift 2
  mkdir -p docs/tasks
  { echo "---"; echo "id: $id"; echo "title: task $id"; echo "type: feature"; echo "status: $st"
    echo "sprint: 1"; echo "priority: P2"; echo "depends_on: []"; echo "deploys: true"; echo "surface: api"
    for l in "$@"; do echo "$l"; done; echo "---"; echo body; } > "docs/tasks/$id.md"
}
j() { python3 "$PROG" --project . --json; }
q() { j | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }

# ---- not adopted ----------------------------------------------------------------------
mkdir -p "$TMP/empty" && cd "$TMP/empty" || exit 1
expect_rc "no docs/tasks: not installed" False "$(q 'd["installed"]')"

# ---- a project ---------------------------------------------------------------------------
p="$TMP/proj"; mkdir -p "$p/.teamwright" "$p/docs/sprints"; cd "$p" || exit 1
git init -q -b main .
cat > .teamwright/config.yml <<'EOF'
version: 1
mode: gate-first
areas:
  - name: ui
    source_dirs: [src]
  - name: core
    source_dirs: [src-tauri/src]
EOF
cat > docs/plan.md <<'EOF'
# Plan

## Stages

| Stage | Scope (FR-NN) | Done when | Target date | Status |
|---|---|---|---|---|
| 0 — Skeleton | FR-01 | it starts | 2026-11-01 | started |
| 1 — Core | FR-02, FR-03 | it works | <date> | not started |

## Out of scope (for now)
EOF
printf '# Sprint 1 — start\n\n## Goal\n\nShip the skeleton.\n\n## Forks (owner decisions needed)\n\n| Question | Options | Decided | decisions.md # |\n|---|---|---|---|\n| Which DB? | A / B | pending | — |\n' > docs/sprints/1.md
mk T-1 DONE "design_ref: FR-01" "analysis:" '  seam: "src/app.ts"'
mk T-2 TODO "design_ref: FR-02" "analysis:" '  seam: "src-tauri/src/main.rs"'
mk T-3 DEFERRED "design_ref: FR-02"
mk T-4 BLOCKED "blocked_on: owner decision on the DB" "design_ref: FR-02"
mk T-5 TODO
git add -A; git commit -qm init

expect_rc "done counts DONE, DEFERRED left out" "1 4 1 25" \
  "$(q '" ".join(str(d["total"][k]) for k in ("done","total","deferred","pct"))')"
expect_rc "longest directory wins: src-tauri/src is core, not ui" "ui:1 core:1 unassigned:2" \
  "$(q '" ".join("%s:%d" % (a["area"], a["total"]) for a in d["by_area"])')"
expect_rc "unanalysed tasks stay unassigned, flagged" "T-4:False T-5:False" \
  "$(q '" ".join("%s:%s" % (u["task"], u["analysed"]) for u in d["unassigned"])')"
expect_rc "stage counts by FR named in the task" "1/1 0/2" \
  "$(q '" ".join("%d/%d" % (s["done"], s["total"]) for s in d["by_stage"])')"
expect_rc "an FR with no task is reported" "FR-03" "$(q '" ".join(d["by_stage"][1]["frs_without_tasks"])')"
expect_rc "current stage is the first unfinished" "1 — Core" "$(q 'd["current_stage"]')"
expect_rc "sprint goal and pending fork" "Ship the skeleton. Which DB?" \
  "$(q 'd["by_sprint"][0]["goal"] + " " + d["owner"]["pending_forks"][0]["fork"]')"
expect_rc "owner decisions come from the router" "decide T-4" \
  "$(q '" ".join("%s %s" % (x["action"], x["task"]) for x in d["owner"]["decisions"])')"
expect_rc "next equals tw-next's decision" \
  "$(python3 "$KIT/scripts/tw-next.py" --project . --json | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["task"])')" \
  "$(q 'd["next"]["action"] + " " + str(d["next"]["task"])')"
expect_rc "no adaptation: adapted false, no milestone" "False None" "$(q 'str(d["adapted"]) + " " + str(d["milestone"])')"

# ---- adaptation ----------------------------------------------------------------------------
cat > .teamwright/progress.json <<'EOF'
{"areas": {"T-5": "docs"},
 "area_rules": [{"area": "ui", "pattern": "task T-4$"}],
 "milestone": {"name": "MVP", "stages": ["0 — Skeleton", "1 — Core", "9 — Missing"]},
 "extra_command": "printf '{\"spec_tasks\": 7}'"}
EOF
expect_rc "per-task override and rule: ui 2, core 1, docs 1, nothing unassigned" "ui:2 core:1 docs:1 unassigned:0" \
  "$(q '" ".join("%s:%d" % (a["area"], a["total"]) for a in d["by_area"])')"
expect_rc "milestone over its stages" "MVP 1/3 9 — Missing" \
  "$(q '"%s %d/%d %s" % (d["milestone"]["name"], d["milestone"]["done"], d["milestone"]["total"], d["milestone"]["missing_stages"][0])')"
expect_rc "extra command output reported apart from the counts" "7 4" "$(q 'str(d["extra"]["spec_tasks"]) + " " + str(d["total"]["total"])')"

echo '{"extra_command": "exit 3"}' > .teamwright/progress.json
q '"\n".join(d["errors"])' | grep -q "exited 3" && ok "a failing extra command is an error, not a crash" \
  || bad "a failing extra command is an error, not a crash"
echo '{broken' > .teamwright/progress.json
q '"\n".join(d["errors"])' | grep -q "progress.json" && ok "a broken progress.json is reported" \
  || bad "a broken progress.json is reported"
python3 "$PROG" --project . | grep -q "^teamwright progress" && ok "human output" || bad "human output"

# open questions waiting for the owner: the router's rule for closed (any language, a link)
PQ="$TMP/pq"; mkdir -p "$PQ/docs"; cd "$PQ" || exit 1; git init -q -b main .
mk T-1 TODO
printf '| ID | Q | Status |\n|---|---|---|\n| OQ-01 | a | Закрыт |\n| OQ-02 | b | → decisions.md #3 |\n| OQ-03 | c | open |\n| OQ-04 | d | Решение за владельцем |\n' > docs/open-questions.md
git add -A; git commit -qm init
expect_rc "progress lists only the questions the router counts as open" "OQ-03 OQ-04" \
  "$(q '" ".join(x["id"] for x in d["owner"]["open_questions"])')"

# what is left in the active sprint, and what blocks each task (#90)
PS="$TMP/ps"; mkdir -p "$PS/docs/sprints" "$PS/.teamwright" "$PS/docs/tasks/T-5.verify"; cd "$PS" || exit 1; git init -q -b main .
printf 'version: 1\nmode: gate-first\nareas:\n  - name: core\n' > .teamwright/config.yml
mk T-1 DONE; mk T-2 TODO; mk T-9 TODO "analysis:" '  seam: "src/a.py"'
git add -A; git commit -qm init
expect_rc "no sprint file: active_sprint is null" None "$(q 'd["active_sprint"]')"
expect_rc "no sprint file: --sprint says so" "no active sprint" "$(python3 "$PROG" --project . --sprint)"
printf '# Sprint 1\n\n## Tasks\n\n| ID | Title |\n|---|---|\n| T-4 | d |\n| T-1 | a |\n| T-3 | c |\n| T-5 | e |\n| T-6 | f |\n| T-7 | g |\n| T-99 | gone |\n' > docs/sprints/1.md
mk T-3 TODO "blocked_on: the owner picks a vendor"
mk T-4 TODO "analysis:" '  seam: "src/b.py"'
sed -i.bak 's/^depends_on: .*/depends_on: [T-1, T-3]/' docs/tasks/T-4.md; rm -f docs/tasks/T-4.md.bak
mk T-5 VERIFY_FAIL "analysis:" '  seam: "src/b.py"'
printf -- '---\ntask: T-5\nround: 1\nresult: FAIL\n---\n' > docs/tasks/T-5.verify/1.md
mk T-6 DEFERRED "absorbed_by: T-2"
mk T-7 TODO
git add -A; git commit -qm sprint
A='d["active_sprint"]'
row() { q "next(t for t in ${A}['open_tasks'] if t['id']=='$1')$2"; }
expect_rc "open tasks in the file's order without DONE, then those only the record puts in the sprint" \
  "T-4 T-3 T-5 T-6 T-7 T-2 T-9" "$(q "' '.join(t['id'] for t in ${A}['open_tasks'])")"
expect_rc "DEFERRED is listed with absorbed_by and not counted" "6 T-2" "$(q "${A}['count']") $(row T-6 "['absorbed_by']")"
expect_rc "an open depends_on is carried, a done one is not" "['T-3']" "$(row T-4 "['waits_for']")"
expect_rc "blocked_on is carried and is a problem" "the owner picks a vendor|blocked" \
  "$(row T-3 "['blocked_on']")|$(row T-3 "['problems'][0]['kind']")"
expect_rc "a seam shared with another open task" "['T-5']" "$(row T-4 "['overlaps']")"
expect_rc "a failed verification names its record" "verification failed: docs/tasks/T-5.verify/1.md" "$(row T-5 "['problems'][0]['text']")"
expect_rc "nothing in the way: no problems" "[]" "$(row T-7 "['problems']")"
expect_rc "a task missing from the sprint file is marked" "False True" "$(row T-2 "['in_sprint_file']") $(row T-7 "['in_sprint_file']")"
expect_rc "an id in the file without a record is named" "['T-99']" "$(q "${A}['no_record']")"
python3 "$PROG" --project . --sprint > "$TMP/left"
grep -qF "  1. T-5: task T-5. VERIFY_FAIL." "$TMP/left" && ok "--sprint: tasks in work first, numbered" || bad "--sprint: tasks in work first, numbered" "$(cat "$TMP/left")"
grep -qF "T-7: task T-7. TODO. No blockers" "$TMP/left" && ok "--sprint: No blockers, never an empty field" || bad "--sprint: No blockers, never an empty field" "$(cat "$TMP/left")"
expect_rc "--sprint --json carries the list alone" "['active_sprint', 'installed']" \
  "$(python3 "$PROG" --project . --sprint --json | python3 -c 'import json,sys; print(sorted(json.load(sys.stdin)))')"

# the first-release block reaches the report (0.32 read it from the wrong place: always null)
expect_rc "no release settings: release is null" None "$(q 'd["release"]')"
printf 'version: 1\nmode: gate-first\nareas:\n  - name: core\nprocess:\n  release:\n    prep: true\n    deadline_days: 10\n' > .teamwright/config.yml
expect_rc "release: day and deadline are reported" "1 10" "$(q '"%s %s" % (d["release"]["day"], d["release"]["deadline_days"])')"

# a red pull request is a problem of its task (stub gh, in the test's own directory)
mkdir -p "${TMP:?}/bin"
cat > "${TMP:?}/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  "issue list") echo '[{"number":7,"title":"T-7: g","labels":[{"name":"teamwright"},{"name":"tw:failed"}],"url":"u","comments":[]}]' ;;
  "run list") echo '[]' ;;
  "pr list") echo '[{"number":8,"title":"x","headRefName":"task/T-7","url":"u","statusCheckRollup":[{"name":"lint","conclusion":"SUCCESS"},{"name":"tests","conclusion":"FAILURE"}]}]' ;;
esac
STUB
chmod +x "$TMP/bin/gh"; git remote add origin https://github.com/example/widget.git
OLD_PATH="$PATH"; PATH="$TMP/bin:$PATH"
expect_rc "red CI on the task's pull request is a problem, the green check is not named" "red CI on pull request #8: tests" \
  "$(row T-7 "['problems'][-1]['text']")"
expect_rc "a failed chain is a problem" "chain failed: Issue #7" "$(row T-7 "['problems'][0]['text']")"
PATH="$OLD_PATH"

# records that live on unmerged task branches (#92)
PB="$TMP/pb"; mkdir -p "$PB/docs/sprints"; cd "$PB" || exit 1; git init -q -b main .
printf '# Sprint 1\n\n## Tasks\n\n| ID | Title |\n|---|---|\n| T-1 | a |\n| T-2 | b |\n| T-3 | c |\n| T-4 | d |\n' > docs/sprints/1.md
mk T-1 TODO; mk T-2 TODO; mk T-3 TODO
git add -A; git commit -qm init
expect_rc "no task branches: no branch_status, T-4 has no record" "True ['T-4'] []" \
  "$(q "all(t['branch_status'] is None for t in ${A}['open_tasks']), ${A}['no_record'], ${A}['branch_only']" | tr -d '(),' )"
on() {  # on BRANCH ID STATUS : a branch from main whose record of ID has STATUS
  git checkout -q -b "$1" main; mk "$2" "$3"; git add -A; git commit -qm "chore(task): $2 $3"; git checkout -q main
}
on task/T-1 T-1 NEEDS_REVIEW
on task/T-4-late T-4 IN_PROGRESS
on feature/T-3 T-3 IN_PROGRESS
expect_rc "a status ahead on the task's own branch is carried" "TODO task/T-1 NEEDS_REVIEW" \
  "$(row T-1 "['status']") $(row T-1 "['branch_status']['branch']") $(row T-1 "['branch_status']['status']")"
expect_rc "a record found only on a branch is named with it, not as missing" "T-4 task/T-4-late IN_PROGRESS []" \
  "$(q "' '.join(${A}['branch_only'][0][k] for k in ('id','branch','status'))") $(q "${A}['no_record']")"
expect_rc "a branch that is not a task branch is not read" None "$(row T-3 "['branch_status']")"
python3 "$PROG" --project . --sprint > "$TMP/left"
grep -qF "T-1: task T-1. TODO (NEEDS_REVIEW on task/T-1)." "$TMP/left" && ok "--sprint shows both statuses" || bad "--sprint shows both statuses" "$(cat "$TMP/left")"
grep -qF -- "- T-4: IN_PROGRESS, only on task/T-4-late" "$TMP/left" && ok "--sprint names the branch-only task" || bad "--sprint names the branch-only task" "$(cat "$TMP/left")"
# squash-merged, then moved on: the old branch says nothing new
git merge -q --squash task/T-1 >/dev/null; git commit -qm "T-1 (#1)"; mk T-1 CODE_COMPLETE; git add -A; git commit -qm "chore(task): T-1 CODE_COMPLETE"
expect_rc "a squash-merged branch adds nothing" "CODE_COMPLETE None" "$(row T-1 "['status']") $(row T-1 "['branch_status']")"
# a branch known only from the remote, already fetched
git update-ref refs/remotes/origin/task/T-2 "$(git checkout -q -b tmp main; mk T-2 IN_PROGRESS; git add -A; git commit -qm t2; git rev-parse HEAD; git checkout -q main; git branch -q -D tmp)"
expect_rc "a fetched remote task branch is read" "origin/task/T-2 IN_PROGRESS" \
  "$(row T-2 "['branch_status']['branch']") $(row T-2 "['branch_status']['status']")"
expect_rc "under the cap: nothing left unread" 0 "$(q "${A}['branches_skipped']")"
expect_rc "over the cap: the number left unread is reported" 1 "$(TEAMWRIGHT_PROGRESS_BRANCHES=2 q "${A}['branches_skipped']")"

# the spec tool's lists as a work source (#21)
FP="$TMP/feat"; mkdir -p "$FP/specs/001-login" "$FP/specs/002-export" "$FP/.teamwright"; cd "$FP" || exit 1; git init -q -b main .
cat > specs/001-login/tasks.md <<'EOF'
# Tasks: login
## Phase 1: Setup
- [x] T001 Create src/auth/session.py
## Phase 3: User Story 1 - Sign in (Priority: P1) 🎯 MVP
- [ ] T002 [P] [US1] Form in src/auth/form.py
- [x] T003 [US1] Route
## Phase 4: User Story 2
- [ ] T004 [US2] Reset
EOF
printf '# Tasks: export\n## Phase 1\n- [X] T001 Csv in src/export/csv.py\n- [ ] T002 Pdf\n' > specs/002-export/tasks.md
mk T-1 DONE; mk T-2 IN_PROGRESS; mk T-3 TODO; mk T-4 TODO
front() { python3 - "docs/tasks/$1.md" "$2" <<'PY'
import sys
p, line = sys.argv[1:]
s = open(p).read(); open(p, "w").write(s.replace("\nstatus:", "\n" + line.replace("|", "\n") + "\nstatus:", 1))
PY
}
git add -A; git commit -qm init
expect_rc "without sources: records only, as before" "None 4" "$(q "d['overall'], d['total']['total']" | tr -d '(),')"
echo '{"sources": [{"kind": "spec-kit", "glob": "specs/*/tasks.md"}]}' > .teamwright/progress.json
front T-1 "design_ref: specs/001-login/tasks.md#T002"
front T-2 "feature: 002"
expect_rc "all = records + items without a record; a linked item counts once" "9 4 5" \
  "$(q "d['overall']['all']['total'], d['overall']['records']['total'], d['overall']['spec_tool']['total']" | tr -d '(),')"
expect_rc "total is all sources" "4 9" "$(q "d['total']['done'], d['total']['total']" | tr -d '(),')"
feat() { q "[f for f in d['by_feature'] if f['feature'] == $1][0]$2"; }
expect_rc "a feature: its records and its free items" "1 3" "$(feat "'001-login'" "['records']['total']") $(feat "'001-login'" "['spec_tool']['total']")"
expect_rc "a feature by its number" 1 "$(feat "'002-export'" "['records']['total']")"
expect_rc "records of no feature have their own row" 2 "$(feat None "['total']")"
expect_rc "ids are compound: the numbers restart in every feature" "['002-export:T002']" "$(feat "'002-export'" "['open_items']")"
expect_rc "MVP per feature: up to the MVP phase, a linked item by its record" "3 3" "$(feat "'001-login'" "['milestone']['done']") $(feat "'001-login'" "['milestone']['total']")"
expect_rc "a feature without an MVP phase has no milestone" None "$(feat "'002-export'" "['milestone']")"
expect_rc "the record is DONE, the list is not ticked: named" "['001-login:T002']" "$(feat "'001-login'" "['out_of_step']")"
front T-3 "analysis:|  seam: src/auth/session.py:10"
front T-4 "feature: 009"
W="$(python3 "$KIT/scripts/tw-next.py" --project . --json | python3 -c 'import json,sys; print("\n".join(json.load(sys.stdin)["warnings"]))')"
grep -qF "T-3 touches files of feature 001-login" <<< "$W" && ok "the router warns: a feature's file, no link" || bad "router warns about the missing link" "$W"
grep -qF "names no feature of the spec tool" <<< "$W" && ok "a feature that does not exist is named" || bad "unknown feature named" "$W"
echo '{"sources": [{"kind": "other", "glob": "x"}, {"kind": "spec-kit", "glob": "../*/tasks.md"}]}' > .teamwright/progress.json
expect_rc "an unknown kind and a glob that finds nothing in the project are errors" 2 "$(q "len(d['errors'])")"

finish
