#!/usr/bin/env bash
# Regression: what the owner's page concludes from the queue, the plan and the specs (#124-#126):
# a stopped or unread queue is never green, a leftover worktree does not reopen a DONE task, a
# requirement whose spec still has open tasks does not "work", the template row is no requirement.
. "$(dirname "$0")/lib.sh"
echo "tw-dashboard-facts"
unset TEAMWRIGHT_LOG_DIR
export CLAUDE_CONFIG_DIR="$TMP/claude" TW_GH="$TMP/bin/gh"
mkdir -p "$TMP/bin"
cat > "$TW_GH" <<'SH'
#!/usr/bin/env bash
[ -n "${GH_FAIL:-}" ] && { echo "$GH_FAIL" >&2; exit 1; }
case "$1" in issue) cat "$GH_ISSUES" ;; run) echo "${GH_RUNS:-[]}" ;; pr) echo "${GH_PRS:-[]}" ;; esac
SH
chmod +x "$TW_GH"
export GH_ISSUES="$TMP/issues.json"
issue() { printf '[{"number":1,"title":"%s: x","labels":[{"name":"teamwright"},{"name":"tw:%s"}],"url":"u1","comments":[]}]' "$1" "$2" > "$GH_ISSUES"; }
# d EXPR - a value of build() for the project in the current directory; L = its lights
d() {
  python3 - "$KIT/scripts/tw-dashboard.py" "$1" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("dash", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
D = M.build("."); L = D["lights"]; P = M.render(D, "en")
print(eval(sys.argv[2]))
PY
}
mk() {  # mk ID STATUS DESIGN_REF [extra front matter]
  printf -- '---\nid: %s\ntitle: task %s\ntype: feature\nstatus: %s\npriority: P2\ndepends_on: []\ndeploys: false\nsurface: api\ndesign_ref: "%s"\n%b---\nbody\n' \
    "$1" "$1" "$2" "$3" "${4:-}" > "docs/tasks/$1.md"
}
new() { mkdir -p "$1/docs/tasks" "$1/.teamwright"; cd "$1" || exit 1; git init -q -b main .
  printf '.teamwright/logs/\n' > .gitignore; printf 'version: 1\nmode: gate-first\nareas:\n  - name: core\n' > .teamwright/config.yml; }
save() { git add -A; git commit -qm "${1:-x}"; }

# ---- the queue works on branches: every record here is still TODO --------------------------------
new "$TMP/queue"; git remote add origin https://github.com/acme/widget.git
mk T-1 TODO ""; mk T-2 TODO "" 'depends_on: [T-1]\n'; save
sed -i.bak 's/^depends_on: \[\]$//' docs/tasks/T-2.md; rm -f docs/tasks/T-2.md.bak; save
flow='"%(state)s %(why)s" % L["flow"]'
issue T-1 stop;                                expect_rc "a stopped chain: Flow is red" "bad halted" "$(d "$flow")"
issue T-1 failed;                              expect_rc "a failed one too" "bad halted" "$(d "$flow")"
issue T-1 implement;                           expect_rc "and one whose run died" "bad halted" "$(d "$flow")"
expect_rc "a running chain is work, not idleness" "ok running" \
  "$(GH_RUNS='[{"status":"in_progress","displayTitle":"teamwright agent T-1 implement","url":"r"}]' d "$flow")"
expect_rc "GitHub did not answer: no colour" "none blind" "$(GH_FAIL="no login" d "$flow")"
echo '[]' > "$GH_ISSUES";                      expect_rc "nothing in work is not green" "none idle" "$(d "$flow")"

# the chain finished, no pull request: the owner's action
git checkout -q -b task/T-1; mk T-1 CODE_COMPLETE ""; save finished; git checkout -q main
issue T-1 finish
open='[(i["kind"], i["id"], i["holds"]) for i in D["decisions"]]'
expect_rc "a finished chain without a pull request waits for the owner, with what it holds" "[('open-pr', 'T-1', 1)]" "$(d "$open")"
d 'P' | grep -q 'open the pull request and merge it' && ok "the page says what to do" || bad "the page says what to do"
expect_rc "with a pull request it is a merge" "merge" \
  "$(GH_PRS='[{"number":9,"title":"T-1: x","headRefName":"task/T-1","url":"p"}]' d 'D["decisions"][0]["kind"]')"
git merge -q --squash task/T-1 >/dev/null; save "T-1 (#9)"
expect_rc "after a squash merge nothing is asked" "[]" "$(d "$open")"

# ---- a worktree left on a merged branch -----------------------------------------------------------------
git worktree add -q "$TMP/left" task/T-1
mk T-1 DONE ""; save "T-1 done"
expect_rc "DONE here wins over the leftover worktree" "1 []" "$(d '"%d %s" % (D["done"], [a["task"] for a in D["age"]])')"
python3 "$KIT/scripts/tw-next.py" --project . --json | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(any(c["action"]=="merge" for c in d["candidates"]))' \
  && ok "the router does not offer to merge it again" || bad "the router does not offer to merge it again"
sed -i.bak 's/^status: DONE/status: IN_PROGRESS/' docs/tasks/T-1.md; rm -f docs/tasks/T-1.md.bak
expect_rc "an open task still takes its state from its worktree" "T-1 CODE_COMPLETE" "$(d '"%(task)s %(status)s" % D["age"][0]')"

# ---- written code waits, it is not work ----------------------------------------------------------------
new "$TMP/wait"; git remote add origin https://github.com/acme/widget.git
at() { export GIT_AUTHOR_DATE="$1 09:00:00 +0000" GIT_COMMITTER_DATE="$1 09:00:00 +0000"; }
ago() { python3 -c 'import datetime as d,sys; print(d.datetime.now(d.timezone.utc).date()-d.timedelta(days=int(sys.argv[1])))' "$1"; }
mkdir -p docs/sprints; printf '# Sprint 1\n\n## Tasks\n\n| Task |\n|---|\n| T-1 |\n' > docs/sprints/1.md
at "$(ago 30)"; mk T-1 TODO ""; mk T-2 TODO ""; save
at "$(ago 28)"; mk T-1 IN_PROGRESS ""; save "chore(task): T-1 TODO→IN_PROGRESS"
at "$(ago 25)"; mk T-1 CODE_COMPLETE ""; save "chore(task): T-1 IN_PROGRESS→CODE_COMPLETE"
at "$(ago 20)"; sed 's/^status: .*/status: DEPLOYED/;s/^depends_on: .*/depends_on: [T-2]/' docs/tasks/T-1.md > x; mv x docs/tasks/T-1.md; save "chore(task): T-1 CODE_COMPLETE→DEPLOYED"
unset GIT_AUTHOR_DATE GIT_COMMITTER_DATE
expect_rc "the work ends with the code, the rest is waiting" "3 25" "$(d '"%(days)d %(waits)d" % D["age"][0]')"
expect_rc "long waiting is yellow, not red" "mid 25" \
  "$(d '(lambda f: "%s %d" % (f["state"], f["oldest"]["waits"]))(M.lights(dict(D, usual=4.0, github={}), [])["flow"])')"
expect_rc "finished code waits for no dependency" "[] []" "$(d '(lambda t: "%s %s" % (t["waits_for"], t["problems"]))(D["sprint"]["open_tasks"][0])')"
printf '[{"number":1,"title":"T-1: x","labels":[{"name":"teamwright"}],"url":"u","comments":[]},{"number":2,"title":"T-2: x","labels":[{"name":"teamwright"}],"url":"u","comments":[]}]' > "$GH_ISSUES"
expect_rc "the queue counts it apart from what can start" "1 1" "$(d '"%(queued)d %(written)d" % D["queue"]')"

# ---- plan and specs ----------------------------------------------------------------------------------------
new "$TMP/plan"
mkdir -p specs/002-returns
printf '# Returns\n\nCovers FR-02 and FR-03 of the product.\n' > specs/002-returns/spec.md; echo '- [ ] x' > specs/002-returns/tasks.md
printf '# R\n\n## 4. Functional requirements\n\n| ID | Requirement |\n|---|---|\n| FR-01 | <When ..., the system shall ...> |\n| FR-02 | Returns |\n| FR-03 | Refunds |\n| FR-04 | Reports |\n' > docs/requirements.md
printf '# Plan\n\n## Stages\n\n| Stage | Scope (FR-NN) | Done when | Target date | Status |\n|---|---|---|---|---|\n| 0 | no FR yet; T-001 … T-003 | x | - | - |\n| 1 | FR-02, FR-03 | x | - | - |\n| 2 | later | x | - | - |\n' > docs/plan.md
for n in 1 2 3; do mk "T-00$n" DONE ""; done
mk T-004 DONE FR-02; mk T-005 TODO "specs/002-returns/tasks.md#T012"; save
expect_rc "a stage counts the task ids its Scope names, ranges too" "3/3 0/0" "$(d '"%d/%d %d/%d" % tuple(x for i in (0, 2) for x in (D["stages"][i]["done"], D["stages"][i]["total"]))')"
d 'P' | grep -q 'not linked to tasks' && ! d 'P' | grep -q '0 of 0' && ok "a stage without links says so, never 0 of 0" || bad "a stage without links says so, never 0 of 0"
expect_rc "a requirement with an open task in its spec does not work" "[]" "$(d 'D["stages"][1]["works"]')"
expect_rc "one named only by a spec is shown as such, not as missing" "['FR-03'] ['FR-04']" "$(d '"%s %s" % (D["stages"][1]["by_spec"], D["unplanned"])')"
mk T-005 DONE "specs/002-returns/tasks.md#T012"; save
expect_rc "once the spec's tasks are done, the one a task names works; the other is not claimed" "['FR-02']" "$(d '[r["fr"] for r in D["stages"][1]["works"]]')"
mk T-006 TODO "specs/gone/spec.md"; save
expect_rc "a spec that is not there is named" "['T-006']" "$(d 'D["lost_specs"]')"

# ---- signals --------------------------------------------------------------------------------------------------
expect_rc "no earlier findings are not growth from zero" "None False" "$(d '"%s %s" % (D["follow_ups"]["before"], L["quality"]["grew"])')"
mk T-007 BLOCKED "" 'blocked_on: "postponed by the owner until the launch (decisions.md #4)"\n'
mk T-008 BLOCKED "" 'blocked_on: "needs the API key, see decisions.md #4"\n'; save
expect_rc "a postponed task needs no answer and is not in work; a quoted decision hides nothing" "['T-007'] ['T-008'] ['T-008']" \
  "$(d '"%s %s %s" % (D["postponed"], [i["id"] for i in D["decisions"]], [a["task"] for a in D["age"]])')"
expect_rc "a task does not hold itself" "mid 0" "$(d '"%(state)s %(holds)d" % L["decisions"]')"
mkdir -p docs/tasks/T-009.reviews; mk T-009 IN_PROGRESS ""
printf -- '---\ntask: T-009\nround: 1\nverdict: REQUEST_CHANGES\ncontext_tool: builtin - timeout\n---\nx\n' > docs/tasks/T-009.reviews/1.md
for n in 10 11 12; do mk "T-0$n" TODO "" 'depends_on: [T-009]\n'; sed -i.bak '/^depends_on: \[\]$/d' "docs/tasks/T-0$n.md"; done; rm -f docs/tasks/*.bak; save
expect_rc "a check without the context tool holds nothing: not red" "4 mid" \
  "$(d '"%d %s" % (len([i for i in D["decisions"] if i["kind"] == "degraded"][0]["unblocks"]), L["decisions"]["state"])')"
printf '| # | Date | Task | Question | Was | Decided |\n|---|---|---|---|---|---|\n| 5 | x | T-009 | T-009.reviews/1 ran without the context tool | - | **accepted** |\n' > docs/decisions.md
expect_rc "an accepted record leaves the list" "[]" "$(d '[i["id"] for i in D["decisions"] if i["kind"] == "degraded"]')"
cp docs/tasks/T-009.reviews/1.md docs/tasks/T-009.reviews/12.md
expect_rc "and a newer one with the same gap asks again" "['T-009']" "$(d '[i["id"] for i in D["decisions"] if i["kind"] == "degraded"]')"
expect_rc "a diverging forecast is red only against a target date" "none no_target bad diverges" \
  "$(d '(lambda f: "%(state)s %(why)s " % f(None) + "%(state)s %(why)s" % f(D["today"]))(lambda t: M.lights(dict(D, target=t, forecast={"why": "diverges"}), [])["schedule"])')"
finish
