#!/usr/bin/env bash
# Regression: scripts/tw-dashboard.py - the page of `/teamwright:progress --html`. Its numbers equal
# tw-progress and tw-metrics, the forecast is repeatable, missing data never looks like zero or
# green, the file loads nothing and escapes what the records say.
. "$(dirname "$0")/lib.sh"
echo "tw-dashboard"
PROG="$KIT/scripts/tw-progress.py"
DASH="$KIT/scripts/tw-dashboard.py"
unset TEAMWRIGHT_LOG_DIR
export CLAUDE_CONFIG_DIR="$TMP/claude"

# d EXPR - a value of build() for the project in the current directory (D = data, M = module)
d() {
  python3 - "$DASH" "$1" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("dash", sys.argv[1]); M = importlib.util.module_from_spec(s); s.loader.exec_module(M)
D = M.build(".")
print(eval(sys.argv[2]))
PY
}

# ---- a project with twelve weeks of history: 15 tasks done, 3 in work, 4 not started -----------
cat > "$TMP/history.py" <<'PY'
import datetime as dt, json, os, subprocess, sys
now = dt.datetime.now(dt.timezone.utc).replace(hour=9, minute=0, second=0, microsecond=0)
def put(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    open(path, "w", encoding="utf-8").write(text)
def commit(days_ago, msg, minute=0):
    when = (now - dt.timedelta(days=days_ago) + dt.timedelta(minutes=minute)).isoformat()
    env = dict(os.environ, GIT_AUTHOR_DATE=when, GIT_COMMITTER_DATE=when)
    subprocess.run(["git", "add", "-A"], check=True)
    subprocess.run(["git", "commit", "-qm", msg, "--allow-empty"], check=True, env=env)
def task(n, status, fr, title=None, more=""):
    put("docs/tasks/T-%d.md" % n, "---\nid: T-%d\ntitle: %s\ntype: feature\nstatus: %s\nsprint: 1\npriority: P2\n"
        "depends_on: []\ndeploys: false\nsurface: api\ndesign_ref: %s\n%s---\nbody\n" % (n, title or "task %d" % n, status, fr, more))
subprocess.run(["git", "init", "-q", "-b", "main", "."], check=True)
put(".gitignore", ".teamwright/logs/\n")
put(".teamwright/config.yml", "version: 1\nmode: gate-first\nlanguage: en\nareas:\n  - name: core\n")
put("docs/plan.md", "# Plan\n\n## Stages\n\n| Stage | Scope (FR-NN) | Done when | Target date | Status |\n|---|---|---|---|---|\n"
    "| 0 - Orders | FR-01, FR-02 | x | - | started |\n| 1 - Returns | FR-03, FR-04 | x | - | not started |\n")
put("docs/requirements.md", "# R\n\n## 4. Functional requirements\n\n| ID | Requirement |\n|---|---|\n| FR-01 | A buyer pays by card |\n"
    "| FR-02 | A buyer sees the order |\n| FR-03 | A buyer returns an order |\n| FR-04 | Reports |\n\n## 5. Next\n")
put("docs/open-questions.md", "| ID | Question | Status |\n|---|---|---|\n| OQ-01 | 14 or 30 days? | open |\n")
for n in range(1, 17):
    task(n, "TODO", "FR-01" if n <= 15 else "FR-02")
commit(84, "docs: plan")
log = []
for n in range(1, 16):                       # one or two a week, each two days long
    end = 82 - 5 * n + (0 if n < 15 else -1)
    fr = "FR-01"
    task(n, "IN_PROGRESS", fr); commit(end + 2, "chore(task): T-%d TODO→IN_PROGRESS" % n)
    task(n, "NEEDS_REVIEW", fr); commit(end + 1, "chore(task): T-%d IN_PROGRESS→NEEDS_REVIEW" % n)
    if n in (2, 12):
        put("docs/tasks/T-%d.reviews/1.md" % n, "---\ntask: T-%d\nround: 1\nreviewer: code-reviewer\nverdict: REQUEST_CHANGES\n---\n\n"
            "| # | Severity | Category | Where | Finding | Required change |\n|---|---|---|---|---|---|\n| 1 | High | toothless-test | a:1 | x | y |\n" % n)
        task(n, "IN_PROGRESS", fr); commit(end + 1, "chore(task): T-%d NEEDS_REVIEW→IN_PROGRESS" % n, 60)
        task(n, "NEEDS_REVIEW", fr); commit(end + 1, "chore(task): T-%d IN_PROGRESS→NEEDS_REVIEW" % n, 120)
    task(n, "CODE_COMPLETE", fr); commit(end, "chore(task): T-%d NEEDS_REVIEW→CODE_COMPLETE" % n, -30)
    task(n, "DONE", fr); commit(end, "chore(task): T-%d CODE_COMPLETE→DONE" % n)
    when = (now - dt.timedelta(days=end + 1)).strftime("%Y-%m-%dT%H:%M:%SZ")
    log.append({"ts": when, "event": "pre", "session_id": "s%d" % n, "tool": "Agent", "subagent_type": "developer", "task_ids": ["T-%d" % n]})
    log.append({"ts": when, "event": "SubagentStop", "session_id": "s%d" % n, "agent_id": "a%d" % n, "agent_type": "developer",
                "tokens": {"claude-sonnet-5-5": {"input": 1000000, "output": 0, "cache_read": 0, "cache_write": 0}}})
task(16, "IN_PROGRESS", "FR-02"); commit(20, "chore(task): T-16 TODO→IN_PROGRESS")
task(16, "BLOCKED", "FR-02", more="blocked_on: OQ-01\n"); commit(19, "chore(task): T-16 IN_PROGRESS→BLOCKED")
task(17, "TODO", "FR-03", "<script>alert(1)</script> & \"co\"")
for n in (18, 19):
    task(n, "TODO", "FR-03", more="blocked_on: OQ-01\n")
commit(3, "docs(tasks): returns")
task(17, "IN_PROGRESS", "FR-03", "<script>alert(1)</script> & \"co\""); commit(1, "chore(task): T-17 TODO→IN_PROGRESS")
put(".teamwright/logs/outcomes.jsonl", "\n".join(json.dumps(r) for r in log) + "\n")
PY
p="$TMP/proj"; mkdir -p "$p"; cd "$p" || exit 1
python3 "$TMP/history.py" || exit 1

out="$(python3 "$PROG" --project . --html 2>"$TMP/err")"; expect_rc "--html exits 0" 0 "$?"
expect_rc "the page lands in the git-ignored log directory and its path is printed" "$(pwd -P)/.teamwright/logs/progress.html" "$(cd "$(dirname "$out")" && pwd -P)/$(basename "$out")"
expect_rc "nothing else is written: the tree stays clean" "" "$(git status --porcelain)"
H=.teamwright/logs/progress.html

# ---- the numbers are those of the other two reports ----------------------------------------------
expect_rc "done and scope equal tw-progress" \
  "$(python3 "$PROG" --project . --json | python3 -c 'import json,sys; t=json.load(sys.stdin)["total"]; print(t["done"], t["total"])')" "$(d 'D["done"], D["scope"]' | tr -d '(),')"
python3 "$KIT/template/scripts/metrics/tw-metrics" --format json --raw-ids --no-auto-events > "$TMP/m.json" 2>/dev/null
expect_rc "tasks closed per week equal tw-metrics" "$(python3 -c 'import json,sys; print(sum(w["tasks_done"] for w in json.load(open(sys.argv[1]))["weekly"]))' "$TMP/m.json")" \
  "$(d 'D["weeks"][-1][1]')"
expect_rc "tw-metrics names what sent a task back and what each role cost" "True True {'developer': 2.0}" \
  "$(python3 -c 'import json,sys; t={x["id"]: x for x in json.load(open(sys.argv[1]))["tasks"]}; print(t["T-2"]["returned_review"], t["T-2"]["returned_to_code"], t["T-1"]["cost_by_role"])' "$TMP/m.json")"
expect_rc "the scope grows by the day the records appear" "16 19" "$(d '"%d %d" % (D["weeks"][0][2], D["weeks"][-1][2])')"

# ---- forecast -------------------------------------------------------------------------------------
expect_rc "a forecast is given: 85 % is not before 50 %, both ahead" True \
  "$(d 'D["today"] < D["forecast"]["p50"] <= D["forecast"]["p85"]')"
expect_rc "the same day and commit give the same dates" "$(d 'D["forecast"]')" "$(d 'D["forecast"]')"
expect_rc "no new tasks is never later than growth" True "$(d 'D["steady"]["p85"] <= D["forecast"]["p85"]')"
expect_rc "a requirement without tasks is named as left out" "['FR-04']" "$(d 'D["unplanned"]')"
grep -q 'Not in the forecast: requirements without tasks (FR-04)' "$H" && ok "the page says what the forecast leaves out" || bad "the page says what the forecast leaves out"
grep -Eq '<h3>All planned tasks are done by [^<]* with 85 % probability</h3>' "$H" && ok "the backlog gives the date with its probability" || bad "the backlog gives the date with its probability" "$(grep -o '<h1>.*</h1>' "$H")"
expect_rc "under eight weeks: too short, not a date" "short" \
  "$(d 'M.forecast({i: dict(t, created=D["today"] - __import__("datetime").timedelta(days=20), done=t["done"] and D["today"]) for i, t in M.timeline({"T-%d" % n: {"status": "DONE" if n < 12 else "TODO"} for n in range(20)}, {}, {}, D["today"]).items()}, D["today"])["why"]')"
expect_rc "scope growing faster than the work: no date" "diverges" "$(d '(lambda dt, t: M.forecast({"T-%d" % n: {"created": t - dt.timedelta(days=7 * (n % 12)), "done": t - dt.timedelta(days=7 * (n % 12)) if n < 12 else None, "left": None, "started": None} for n in range(60)}, t)["why"])(__import__("datetime"), D["today"])')"

# ---- age, decisions, stages -------------------------------------------------------------------------
expect_rc "age runs from the start of the work; a blocked task waits for the owner" "T-16 20 True True" \
  "$(d '"%(task)s %(days)d %(owner)s %(stuck)s" % D["age"][0]')"
expect_rc "a task with the agents is not the owner's" "T-17 1 False False" "$(d '"%(task)s %(days)d %(owner)s %(stuck)s" % D["age"][1]')"
expect_rc "one question holds three tasks: red" "bad 3" "$(d '"%(state)s %(holds)d" % D["lights"]["decisions"]')"
expect_rc "twice the usual age: red" bad "$(d 'D["lights"]["flow"]["state"]')"
expect_rc "a requirement works when all its tasks are done" "FR-01 A buyer pays by card" "$(d '"%(fr)s %(title)s" % D["stages"][0]["works"][0]')"
expect_rc "and only then" "1 0" "$(d '" ".join(str(len(s["works"])) for s in D["stages"])')"
expect_rc "without a target date the schedule has no colour" "none no_target" "$(d '"%(state)s %(why)s" % D["lights"]["schedule"]')"

# ---- quality and roles ---------------------------------------------------------------------------------
expect_rc "first-pass share of the last four weeks" "4 of 5" "$(d '(lambda v: "%d of %d" % (sum(v), len(v)))(D["quality"][0]["after"])')"
expect_rc "one task more or less is within chance" chance "$(d 'D["quality"][0]["verdict"]')"
expect_rc "a clear change is not" "worse better" "$(d 'M.verdict([1] * 12, [0] * 9 + [1], True) + " " + M.verdict([5, 6, 5, 7, 6, 5, 6], [1, 2, 1, 1, 2, 1, 2], False)')"
expect_rc "under five tasks: no verdict" few "$(d 'M.verdict([1] * 4, [0] * 9, True)')"
expect_rc "a toothless test counts against the test-writer, and the investigator is not blamed" "4 5" \
  "$(d '"%d %d" % (sum(D["roles"][1]["after"]), sum(D["roles"][0]["after"]))')"
expect_rc "cost by role covers the tasks it is known for" "[('developer', 10.0)] 5 5" "$(d '"%s %d %d" % (D["cost"]["parts"], D["cost"]["known"], D["window"]["new"])')"

# ---- the file -------------------------------------------------------------------------------------------
grep -q '&lt;script&gt;alert(1)&lt;/script&gt; &amp; &quot;co&quot;' "$H" && ! grep -q '<script' "$H" \
  && ok "record text is escaped and the page has no script" || bad "record text is escaped and the page has no script"
grep -Eiq '(src|href)=|url\(|@import|https?://' "$H" && bad "the page loads nothing" "$(grep -Eio '.{20}((src|href)=|url\(|https?://).{40}' "$H" | head -3)" || ok "the page loads nothing"
python3 - "$H" <<'PY' && ok "every tag is closed in order" || bad "every tag is closed in order"
import html.parser, sys
void, stack = {"meta", "br", "path", "circle", "polygon", "polyline"}, []
class P(html.parser.HTMLParser):
    def handle_starttag(self, t, a):
        if t not in void: stack.append(t)
    def handle_startendtag(self, t, a): pass
    def handle_endtag(self, t):
        assert stack and stack.pop() == t, t
P().feed(open(sys.argv[1], encoding="utf-8").read()); assert not stack, stack
PY
sed -i.bak 's/^language: en/language: ru/' .teamwright/config.yml; rm -f .teamwright/config.yml.bak
python3 "$PROG" --project . --html "$TMP/ru.html" >/dev/null
grep -q '<html lang="ru">' "$TMP/ru.html" && grep -q 'Ждут вашего решения: ' "$TMP/ru.html" && ok "the page follows the project's language" || bad "the page follows the project's language"
expect_rc "every language has every phrase or falls back on purpose" "date date_year money" \
  "$(python3 -c 'import importlib.util,sys
s=importlib.util.spec_from_file_location("p",sys.argv[1]);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
print(*sorted(set(m.STRINGS["en"])-set(m.STRINGS["ru"])), *sorted(set(m.STRINGS["ru"])-set(m.STRINGS["en"])))' "$KIT/scripts/tw-dashboard-page.py")"
git checkout -q .teamwright/config.yml
echo mine > "$TMP/mine.html"
python3 "$PROG" --project . --html "$TMP/mine.html" >/dev/null 2>&1; expect_rc "a file it did not write is refused" 1 "$?"
expect_rc "and left as it was" mine "$(cat "$TMP/mine.html")"
python3 "$PROG" --project . --html "$TMP/ru.html" >/dev/null; expect_rc "its own page is replaced" 0 "$?"
python3 "$PROG" --project . --html --json >/dev/null 2>&1; expect_rc "--html with --json is refused" 2 "$?"

# ---- settings -------------------------------------------------------------------------------------------
echo '{"dashboard": {"target_date": "2000-01-01", "holds_bad": 9, "first_pass_ok": "x", "colour": 1}}' > .teamwright/progress.json
expect_rc "a target already missed is red; a higher limit makes the decisions yellow" "bad mid" \
  "$(d 'D["lights"]["schedule"]["state"] + " " + D["lights"]["decisions"]["state"]')"
expect_rc "a wrong or unknown setting is reported and the default stays" "2 75" "$(d '"%d %d" % (len(D["errors"]), D["settings"]["first_pass_ok"])')"
echo '{"dashboard": {"target_date": "2999-01-01"}}' > .teamwright/progress.json
expect_rc "a target far ahead is green" ok "$(d 'D["lights"]["schedule"]["state"]')"

# ---- no data is never zero or green ----------------------------------------------------------------------
e="$TMP/bare"; mkdir -p "$e/docs/tasks"; cd "$e" || exit 1
printf -- '---\nid: T-1\ntitle: one\nstatus: IN_PROGRESS\n---\nbody\n' > docs/tasks/T-1.md
python3 "$PROG" --project . --html "$TMP/bare.html" >/dev/null; expect_rc "no git, plan, sprint or journal: still a page" 0 "$?"
expect_rc "signals without data have no colour" "decisions-ok flow-none quality-none schedule-none" \
  "$(grep -o 'data-light="[a-z-]*"' "$TMP/bare.html" | cut -d'"' -f2 | sort | tr '\n' ' ' | sed 's/ $//')"
grep -q 'no data in the journal' "$TMP/bare.html" && grep -q 'Not read: ' "$TMP/bare.html" && ok "what was not read is named" || bad "what was not read is named"
mkdir -p "$TMP/none"; cd "$TMP/none" || exit 1
python3 "$PROG" --project . --html "$TMP/none.html" | grep -q adopt; expect_rc "not set up: says so" 0 "$?"
[ ! -e "$TMP/none.html" ]; expect_rc "and writes nothing" 0 "$?"

finish
