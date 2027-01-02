#!/usr/bin/env bash
# Regression: the first screen of the owner's page is about the nearest stage of the plan (#127):
# its date, its risk, the task that holds it, what the owner does now. The rest of the backlog
# does not move it, a delivered stage stays delivered, and the totals add up.
. "$(dirname "$0")/lib.sh"
echo "tw-dashboard-release"
unset TEAMWRIGHT_LOG_DIR
export CLAUDE_CONFIG_DIR="$TMP/claude"
# d EXPR - a value of build(); R = the nearest stage, P = the page in English
d() {
  python3 - "$KIT/scripts/tw-dashboard.py" "$1" <<'PY'
import datetime as dt, importlib.util, sys
s = importlib.util.spec_from_file_location("dash", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
D = M.build("."); R = D["release"]; P = M.render(D, "en")
print(eval(sys.argv[2]))
PY
}
cat > "$TMP/history.py" <<'PY'
import datetime as dt, os, subprocess
now = dt.datetime.now(dt.timezone.utc).replace(hour=0, minute=5, second=0, microsecond=0)
def put(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    open(path, "w", encoding="utf-8").write(text)
def commit(days_ago, msg):
    when = (now - dt.timedelta(days=days_ago)).isoformat()
    subprocess.run(["git", "add", "-A"], check=True)
    subprocess.run(["git", "commit", "-qm", msg, "--allow-empty"], check=True, env=dict(os.environ, GIT_AUTHOR_DATE=when, GIT_COMMITTER_DATE=when))
def task(n, status, fr, after="", more=""):
    put("docs/tasks/T-%d.md" % n, "---\nid: T-%d\ntitle: task %d\ntype: feature\nstatus: %s\npriority: P2\ndepends_on: [%s]\n"
        "deploys: false\nsurface: api\ndesign_ref: %s\n%s---\nbody\n" % (n, n, status, after, fr, more))
subprocess.run(["git", "init", "-q", "-b", "main", "."], check=True)
put(".gitignore", ".teamwright/logs/\n")
put(".teamwright/config.yml", "version: 1\nmode: gate-first\nareas:\n  - name: core\n")
target = (now + dt.timedelta(days=21)).date()
put("docs/plan.md", "# Plan\n\n## Stages\n\n| Stage | Scope (FR-NN) | Done when | Target date | Status |\n|---|---|---|---|---|\n"
    "| Orders | FR-01 | x | - | delivered |\n| Returns | FR-02, FR-03 | x | %s | in progress |\n| Reports | FR-04 | x | - | not started |\n" % target)
put("docs/requirements.md", "# R\n\n## 4. Functional requirements\n\n| ID | Requirement |\n|---|---|\n| FR-01 | A buyer pays |\n"
    "| FR-02 | A buyer returns an order |\n| FR-03 | Money goes back to the card |\n| FR-04 | Reports |\n")
put("docs/open-questions.md", "| ID | Question | Status |\n|---|---|---|\n| OQ-01 | 14 or 30 days? | open |\n| OQ-02 | Which colour? | open |\n")
for n in range(1, 13):
    task(n, "TODO", "FR-01")
commit(84, "docs: plan")
for n in range(1, 13):
    end = 82 - 6 * n
    task(n, "IN_PROGRESS", "FR-01"); commit(end + 1, "chore(task): T-%d TODO→IN_PROGRESS" % n)
    task(n, "DONE", "FR-01"); commit(end, "chore(task): T-%d IN_PROGRESS→DONE" % n)
task(20, "TODO", "FR-02")
task(21, "TODO", "FR-03", "T-30", "blocked_on: OQ-01\n"); task(22, "TODO", "FR-03", "T-21"); task(23, "TODO", "FR-03", "T-22")
task(30, "TODO", "none"); task(31, "TODO", "none", more="blocked_on: OQ-02\n")
task(40, "TODO", "FR-04"); task(41, "TODO", "FR-01")
commit(9, "docs(tasks): returns")
task(20, "IN_PROGRESS", "FR-02"); commit(4, "chore(task): T-20 TODO→IN_PROGRESS")
task(20, "DONE", "FR-02"); commit(2, "chore(task): T-20 IN_PROGRESS→DONE")
PY
p="$TMP/proj"; mkdir -p "$p"; cd "$p" || exit 1
python3 "$TMP/history.py" || exit 1
cp -R "$p" "$TMP/own"

expect_rc "the nearest undelivered stage is named, with its date and a risk" "Returns 21 True" \
  "$(d '"%s %d %s" % (R["stage"], (R["target"] - D["today"]).days, "share" in D["lights"]["schedule"])')"
d 'P' | grep -Eq '<h1>Returns: due [^<]+</h1>' && ok "the headline is the stage and its date" || bad "the headline is the stage and its date" "$(d 'P' | grep -o '<h1>.*</h1>')"
expect_rc "what holds it: the head of the longest chain, also outside the stage" "T-30 3 1" "$(d '"%s %d %d" % (R["chain"][0]["task"], R["behind"], R["outside"])')"
expect_rc "the chain in its order" "T-30 T-21 T-22 T-23" "$(d '" ".join(c["task"] for c in R["chain"])')"
expect_rc "the decision this stage needs comes first, the other is marked as not for it" "OQ-01:stage OQ-02:later" \
  "$(d '" ".join("%(id)s:%(when)s" % i for i in M._load("tw-dashboard-page").ordered(D))')"
expect_rc "what is new this week, in the requirement's words" "A buyer returns an order" "$(d 'D["news"][0]["title"]')"
expect_rc "each requirement of the stage has its state" "r_works r_todo" "$(d '" ".join(q["state"] for q in R["reqs"])')"
expect_rc "a later task on a delivered stage leaves it delivered and is an addition" "True ['T-41']" \
  "$(d '"%s %s" % (D["stages"][0]["delivered"], [t["task"] for t in D["improve"]])')"
expect_rc "every open task is counted once" "3 1 1 2 True" \
  "$(d '"%d %d %d %d %s" % (*[len(D["where"][k]) for k in ("near", "other", "after", "none")], sum(map(len, D["where"].values())) == D["scope"] - D["done"])')"

before="$(d 'R["forecast"]')"
expect_rc "the stage has a forecast" True "$(d 'R["forecast"].get("p85") is not None')"
sed 's/^id: .*/id: T-50/' docs/tasks/T-31.md > docs/tasks/T-50.md; git add -A; git commit -qm "docs(tasks): more"
expect_rc "a new task in no stage does not move its date" "$before" "$(d 'R["forecast"]')"

echo x > stray.txt; git add stray.txt
expect_rc "uncommitted files are for the team, not for the owner" "tree False" \
  "$(d '"%s %s" % (D["team"][0]["kind"], any(i["kind"] == "tree" and i.get("files") for i in D["decisions"]))')"
git rm -qf stray.txt

expect_rc "a cost known for part of the tasks gives no trend" "partial few" \
  "$(python3 - "$KIT/scripts/tw-dashboard.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("dash", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
print(M.known_enough({"before": [1] * 20, "after": [2] * 19, "verdict": "worse"}, 20, 41)["verdict"],
      M.known_enough({"before": [1], "after": [2], "verdict": "few"}, 20, 41)["verdict"])
PY
)"
expect_rc "a chart that crosses a year names the years" True \
  "$(d '(lambda a: a.year == D["today"].year or str(a.year) in P)(D["weeks"][0][0])')"
expect_rc "the forecast leaves most of the width to the work done" True \
  "$(python3 - "$KIT/scripts/tw-dashboard-page.py" <<'PY'
import datetime as dt, html, importlib.util, re, sys
s = importlib.util.spec_from_file_location("page", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
t = dt.date(2026, 12, 1); w = M.Words("en", lambda v: html.escape(str(v)))
d = {"today": t, "weeks": [(t - dt.timedelta(days=7 * n), 10 - n, 20) for n in range(9, -1, -1)], "forecast": {"p50": dt.date(2027, 9, 1), "p85": dt.date(2028, 3, 1)}}
svg = M.burn_svg(d, w, 1180, 360, "wide")
print(float(re.search(r'<path d="M([\d.]+) 26V', svg).group(1)) > 34 + .59 * (1180 - 46) and "2028" in svg and " 2026</text>" in svg)
PY
)"
expect_rc "a chain with a cycle ends" "2" \
  "$(python3 - "$KIT/scripts/tw-dashboard.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("dash", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
print(len(M.chain_of({"T-1": {"depends_on": ["T-2"]}, "T-2": {"depends_on": ["T-1"]}}, {"T-1", "T-2"})))
PY
)"

# ---- the plan's words ------------------------------------------------------------------------------------
sed -i.bak 's/| in progress |/| shipped |/' docs/plan.md
expect_rc "a stage the plan calls shipped gives way to the next one" "Reports Returns" "$(d 'R["stage"] + " " + R["previous"]')"
d 'P' | grep -q 'The plan has no target date for it' && ok "no date: says so" || bad "no date: says so"
expect_rc "and the schedule has no colour" "none" "$(d 'D["lights"]["schedule"]["state"]')"
sed 's/| Returns | FR-02, FR-03 | x | [0-9-]* |/| Returns | FR-02, FR-03 | x | mid January |/;s/| shipped |/| done 1\/2 |/' docs/plan.md > x; mv x docs/plan.md
expect_rc "a half-done status is not delivered, words are not a date" "Returns None" "$(d '"%s %s" % (R["stage"], R["target"])')"
d 'P' | grep -q 'mid January” is not a date' && ok "the page quotes what the plan says" || bad "the page quotes what the plan says"
git rm -q docs/plan.md -f; rm -f docs/plan.md.bak
expect_rc "without a plan the page is about the whole backlog" "None True" "$(d '"%s %s" % (R, "<h1>" in P)')"

# ---- what the owner is told beside the date (#131) --------------------------------------------------------
cd "$TMP/own" || exit 1
ci() { git add -A; git commit -qm "$1"; }
rec() {  # rec N STATUS FR DEPENDS ACCEPTANCE
  printf -- '---\nid: T-%s\ntitle: task %s\ntype: feature\nstatus: %s\npriority: P2\ndepends_on: [%s]\ndeploys: false\nsurface: api\ndesign_ref: %s\n---\n\n## Acceptance\n\n%s\n' "$1" "$1" "$2" "$4" "$3" "$5" > "docs/tasks/T-$1.md"
}
rec 23 TODO FR-03 T-22 '- [ ] The refund is refused after 30 days
- [ ] The owner reads the **pages** and starts the publication
- [x] The owner chose the texts'
ci "docs(tasks): acceptance"
expect_rc "the owner's own work in a later task is announced now" "T-23: The owner reads the pages and starts the publication" \
  "$(d '"; ".join("%(task)s: %(what)s" % c for c in R["coming"])')"
d 'P' | grep -q 'Later, for you: 1' && ok "the first screen says it" || bad "the first screen says it"

git switch -q -c task/T-30; sed -i.bak 's/^status: TODO/status: IN_PROGRESS/' docs/tasks/T-30.md; rm -f docs/tasks/T-30.md.bak; ci "chore(task): T-30 TODO→IN_PROGRESS"; git switch -q main
expect_rc "a task its own branch has started is in work, not 'not started'" "IN_PROGRESS" "$(d 'R["chain"][0]["status"]')"
git switch -q task/T-30; sed -i.bak 's/^status: IN_PROGRESS/status: DONE/' docs/tasks/T-30.md; rm -f docs/tasks/T-30.md.bak; ci "chore(task): T-30 IN_PROGRESS→DONE"; git switch -q main
expect_rc "done on a branch that is not merged is written, not done" "CODE_COMPLETE False" \
  "$(d '"%s %s" % (R["chain"][0]["status"], "T-30" not in R["scope"])')"

rec 41 DONE FR-01 "" "- [x] x"; ci "chore(task): T-41 TODO→DONE"
expect_rc "a follow-up closed on a released requirement is not news" "['FR-02']" "$(d '[n["fr"] for n in D["news"]]')"
expect_rc "a stage that was out a week ago is not news" "[]" "$(d 'D["shipped"]')"
d 'P' | grep -q '<div>Orders<small>Delivered</small></div>' && ok "a delivered stage says delivered" || bad "a delivered stage says delivered" "$(d 'P' | grep -o '<div>Orders.\{80\}')"

expect_rc "nothing can leave a stage that is one chain" "[]" "$(d 'R["spare"]')"
for n in 24 25 26 27; do rec $n TODO FR-03 "" "- [ ] x"; done; rec 28 TODO FR-03 T-27 "- [ ] x"
rec 22 TODO FR-03 "T-21, T-26" "- [ ] x"; ci "docs(tasks): more of the stage"
expect_rc "what could leave: not started, off the chain, nothing that stays waits for it" "T-24 T-25 T-27 T-28" "$(d '" ".join(t["task"] for t in R["spare"])')"
expect_rc "the smaller stage has an earlier date" True "$(d 'R["less"]["p85"] < R["forecast"]["p85"]')"
d 'P' | grep -q 'Move the date to .*Or take 4 tasks out of the stage: then by' && ok "late: two ways to be on time" || bad "late: two ways to be on time" "$(d 'D["lights"]["schedule"]')"

printf '{"dashboard": {"max_spread_days": 1}}\n' > .teamwright/progress.json
expect_rc "a backlog date less certain than the limit is not shown" "True False" \
  "$(d '"%s %s" % ("Too uncertain to give a date for the whole backlog" in P, "All planned tasks are done by" in P)')"
printf '{"dashboard": {"max_spread_days": 3650}}\n' > .teamwright/progress.json
expect_rc "within the limit it is" "False True" \
  "$(d '"%s %s" % ("Too uncertain to give a date for the whole backlog" in P, "All planned tasks are done by" in P)')"

sed -i.bak 's/| in progress |/| delivered |/' docs/plan.md; rm -f docs/plan.md.bak; ci "docs: Returns is out"
expect_rc "a stage that came out this week is the news, its requirements are not repeated" "['Returns'] []" "$(d '"%s %s" % (D["shipped"], D["news"])')"
d 'P' | grep -q '<b>Returns is out</b>' && ok "the first screen says which stage is out" || bad "the first screen says which stage is out"
finish
