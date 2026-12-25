#!/usr/bin/env bash
# Regression: tw-ready.py - a task enters the autonomous contour only when its record is enough
# to finish it without a question, and analysis can be kept to sessions with a person (#117).
. "$(dirname "$0")/lib.sh"
echo "tw-ready"
R="$KIT/scripts/tw-ready.py"; N="$KIT/scripts/tw-next.py"; S="$KIT/scripts/tw-sprint.py"; B="$KIT/scripts/tw-blockers.py"
P="$TMP/proj"; mkdir -p "$P/docs/tasks" "$P/.teamwright/sessions" "$P/app" "$TMP/bin"; cd "$P" || exit 1
git init -q -b main .
printf '.teamwright/sessions/\n' > .gitignore
cfg() { printf 'version: 1\nmode: enforce\nareas:\n  - name: core\nprocess:\n  autonomy:\n    start: auto\n%s' "${1:-}" > .teamwright/config.yml; }
LOCAL='  stages:
    analyze:
      where: local
'
cfg
echo one > app/a.py
printf '| ID | Q | Status |\n|---|---|---|\n| OQ-01 | q | open |\n' > docs/open-questions.md
# mk ID STATUS KIND SURFACE ACCEPTANCE [EXTRA-BODY]
mk() {
  printf -- '---\nid: %s\ntitle: task %s\ntype: feature\nchange_kind: "%s"\nstatus: %s\nstage: "%s"\npriority: P2\ndeploys: false\nsurface: "%s"\ndepends_on: []\nblocked_on: ""\nanalysis:\n  root_cause: "x"\n  evidence: "%s"\n  invariant: "i"\n  seam: "app/a.py"\n  approach: "a"\n---\n\n## Context\n\nwhy\n\n## Acceptance\n\n%s\n%s\n' \
    "$1" "$1" "$3" "$2" "${STAGE:-}" "$4" "${EVID-app/a.py:1}" "$5" "${6:-}" > "docs/tasks/$1.md"
}
GOOD='- [ ] it works
- [ ] Failure branch: empty input -> an error'
save() { git add -A; git commit -qm "${1:-chore: x}"; }
why() { python3 "$R" check "$1" --project . 2>&1; }
says() { case "$(why "$2")" in *"$3"*) ok "$1" ;; *) bad "$1" "$(why "$2")" ;; esac; }
rec() { python3 "$R" record "$@" --project . 2>&1; }
none() { echo '{"questions": []}' > "$TMP/none.json"; rec "$1" --questions "$TMP/none.json" "${@:2}"; }

# ---- facts ----
mk T-1 TODO "" none "- [ ] <criterion, checkable>"; says "a template placeholder is not a criterion" T-1 "Acceptance has no criterion"
mk T-1 TODO "" none "- [ ] works"; says "no failure branch" T-1 "no \`Failure branch:\`"
mk T-1 TODO "" "" "$GOOD"; says "no surface" T-1 "\`surface\` is empty"
mk T-1 TODO "" none "$GOOD" "Depends on OQ-01."; says "an unanswered question" T-1 "unanswered OQ-01"
rec T-1 --questions /dev/null >/dev/null; expect_rc "no JSON: an error, nothing written" "2 no" "$? $([ -f docs/tasks/T-1.ready.json ] && echo yes || echo no)"
mk T-1 TODO "" none "$GOOD"; says "facts alone are not a check" T-1 "no readiness check"

# ---- the dry run ----
case "$(rec T-1)" in *"a dry run is needed"*) ok "an ordinary task needs the dry run" ;; *) bad "an ordinary task needs the dry run" "$(rec T-1)" ;; esac
echo '{"questions": [{"stage": "implement", "question": "which limit?", "answer": "", "where": "Acceptance"}]}' > "$TMP/q.json"
case "$(rec T-1 --questions "$TMP/q.json")" in *"unanswered: which limit?"*) ok "an unanswered question is refused" ;; *) bad "an unanswered question is refused" ;; esac
echo '{"questions": [{"stage": "implement", "question": "which limit?", "answer": "10", "where": "chat"}]}' > "$TMP/q.json"
case "$(rec T-1 --questions "$TMP/q.json")" in *"not where a stage reads it"*) ok "an answer left in the chat is refused" ;; *) bad "an answer left in the chat is refused" ;; esac
[ -f docs/tasks/T-1.ready.json ] && bad "a refused check writes nothing" || ok "a refused check writes nothing"
echo '{"questions": [{"stage": "implement", "question": "which limit?", "answer": "10", "where": "Acceptance"}]}' > "$TMP/q.json"
rec T-1 --questions "$TMP/q.json" >/dev/null; expect_rc "every question answered: ready" "0 T-1: ready" "$? $(why T-1)"
sedi 's/^status: TODO/status: ANALYSIS/' docs/tasks/T-1.md; expect_rc "a status move keeps the check" "T-1: ready" "$(why T-1)"
sedi 's/it works/it works twice/' docs/tasks/T-1.md; says "a changed Acceptance makes the check stale" T-1 "changed after its readiness check"
printf '\n## Autonomy\n\n### Assumptions\n' >> docs/tasks/T-1.md; none T-1 >/dev/null
printf -- '- took 10\n' >> docs/tasks/T-1.md; expect_rc "an assumption written by a stage keeps the check" "T-1: ready" "$(why T-1)"
mk T-2 TODO docs none "- [ ] text is right"; rec T-2 >/dev/null; expect_rc "docs: the facts are enough" "T-2: ready" "$(why T-2)"

# ---- the owner's override: only the person's answer ----
mk T-3 TODO "" none "- [ ] works"
answer() { printf '{"ts": "%s", "tasks": ["%s"], "question": "q", "answer": "%s"}\n' "$3" "$1" "$2" >> .teamwright/sessions/owner-answers.jsonl; }
CLAUDECODE=1 rec T-3 --anyway >/dev/null; expect_rc "an agent cannot start it anyway by itself" 1 "$?"
answer T-3 "Start anyway" "2020-01-01T00:00:00Z"
CLAUDECODE=1 rec T-3 --anyway >/dev/null; expect_rc "an answer older than the record does not count" 1 "$?"
answer T-3 "Start anyway" "2099-01-01T00:00:00Z"
CLAUDECODE=1 rec T-3 --anyway >/dev/null; expect_rc "the owner's answer opens it, on record" "0 True T-3: ready" \
  "$? $(python3 -c 'import json; print(json.load(open("docs/tasks/T-3.ready.json"))["anyway"])') $(why T-3)"
out="$(hook_json Write s1 "file_path=$P/docs/tasks/T-3.ready.json" "content={}" | CLAUDE_PROJECT_DIR="$P" bash "$HOOKS/review-gate.sh")"
expect_deny "an agent cannot write the check itself" "$out" "STATE GUARD"
out="$(hook_json Bash s1 "command=echo '{}' > docs/tasks/T-3.ready.json" | CLAUDE_PROJECT_DIR="$P" bash "$HOOKS/review-gate.sh")"
expect_deny "nor from the shell" "$out" "never by shell commands"
out="$(hook_json Bash s1 "command=git add docs/tasks/T-3.ready.json" | CLAUDE_PROJECT_DIR="$P" bash "$HOOKS/review-gate.sh")"
expect_allow "committing it is allowed" "$out"

# ---- the router: the start of a chain ----
rm -f docs/tasks/*; mk T-1 TODO "" none "$GOOD"; save
hl() { python3 "$N" --json --project . | python3 -c 'import json,sys; d=json.load(sys.stdin); h=d["headless"]; print(d["action"], h["run"], h["task"], h["stage"])'; }
expect_rc "not ready: a person may start it, a job does not" "start False None None" "$(hl)"
python3 "$N" --json --project . | python3 -c 'import json,sys; h=json.load(sys.stdin)["headless"]; sys.exit("no readiness check" not in h["reason"] or h["decisions"][0]["task"] != "T-1")' \
  && ok "the reason names what is missing" || bad "the reason names what is missing"
req() { python3 "$N" --json --stage "$1" --project . | python3 -c 'import json,sys; r=json.load(sys.stdin)["request"]; print(r["ok"], r["hint"])'; }
case "$(TEAMWRIGHT_HEADLESS=1 req analyze)" in "False "*) ok "inside a job the analyze stage refuses it too" ;; *) bad "inside a job the analyze stage refuses it too" "$(TEAMWRIGHT_HEADLESS=1 req analyze)" ;; esac
none T-1 >/dev/null; expect_rc "ready: the job runs" "start True T-1 analyze" "$(hl)"
rm -f docs/tasks/T-1.ready.json
STAGE=red-tests mk T-1 IN_PROGRESS "" none "$GOOD"; save
expect_rc "a chain past its first stage goes on" "continue True T-1 red-tests" "$(hl)"

# ---- analysis only with a person ----
cfg "$LOCAL"; mk T-1 TODO "" none "$GOOD"; none T-1 >/dev/null; save
expect_rc "local: a job never starts analyze" "start False None None" "$(hl)"
case "$(CI=true req analyze)" in "False "*"analysis is done with a person"*) ok "local: analyze in a job refuses with the reason" ;; *) bad "local: analyze in a job refuses with the reason" "$(CI=true req analyze)" ;; esac
expect_rc "local: a person's session still analyses" "True " "$(req analyze)"
mk T-1 VERIFY_FAIL "" none "$GOOD"; save
expect_rc "local: a task sent back to analysis waits, no loop" "False None" "$(hl | cut -d' ' -f2,3)"
STAGE=red-tests mk T-1 IN_PROGRESS "" none "$GOOD"; none T-1 >/dev/null; save
says "local: an analysis nobody approved" T-1 "has not approved the analysis"
expect_rc "local: the contour does not take it" "continue False None None" "$(hl)"
answer T-1 "Rework analysis" "2099-01-01T00:00:00Z"
CLAUDECODE=1 none T-1 --approved >/dev/null; expect_rc "local: 'Rework analysis' is not an approval" 1 "$?"
answer T-1 "Approve analysis" "2099-01-02T00:00:00Z"
CLAUDECODE=1 none T-1 --approved >/dev/null; expect_rc "local: approved" 0 "$?"; save
expect_rc "local: the contour starts at red-tests" "continue True T-1 red-tests" "$(hl)"
echo two > app/other.py; save; expect_rc "local: another file changing keeps the approval" "T-1: ready" "$(why T-1)"
echo two > app/a.py; save; says "local: a cited file that changed needs a new approval" T-1 "app/a.py"
CLAUDECODE=1 none T-1 --approved >/dev/null; sedi 's/approach: "a"/approach: "b"/' docs/tasks/T-1.md
says "local: a changed analysis needs a new approval" T-1 "analysis changed after"
printf '\n## Tests\n\ntest_a\n' >> docs/tasks/T-1.md; sedi 's/approach: "b"/approach: "a"/' docs/tasks/T-1.md
echo three > app/a.py; save
expect_rc "local: its own code does not stop a task already in work" "continue True T-1 red-tests" "$(hl)"
mk T-2 TODO docs none "- [ ] text"; rec T-2 >/dev/null; expect_rc "local: docs needs no approval" "T-2: ready" "$(why T-2)"

# ---- a stop that is on record ----
cfg; rm -f docs/tasks/*
STAGE=implement mk T-1 IN_PROGRESS "" none "$GOOD" '
## Tests

test_a

## Handoff

### 1 — implement — missing-decision
Question: which limit?
Known: app/a.py:1
Answer:'; save "chore(task): T-1 handoff"
hr() { python3 "$N" --json --project . | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["action"], d["headless"]["run"], "which limit?" in d["reason"])'; }
expect_rc "an open handoff stops the chain, with the question" "decide False True" "$(hr)"
mkdir -p .teamwright/logs; : > .teamwright/logs/outcomes.jsonl
expect_rc "an emptied journal does not restart it" "decide False True" "$(hr)"
rm -rf .teamwright/logs
python3 "$B" --json --project . | python3 -c 'import json,sys; i=json.load(sys.stdin)["items"]; sys.exit(not any(x["kind"]=="handoff" and "which limit?" in x["need"] for x in i))' \
  && ok "blockers shows the question" || bad "blockers shows the question"
sedi 's/^Answer:$/Answer: 10/' docs/tasks/T-1.md; save "chore(task): T-1 answered"
expect_rc "an answer lets the stage go on" "continue True False" "$(hr)"

# ---- the queue ----
git remote add origin https://github.com/acme/widget.git
cat > "$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
case "$1 $2" in
  "issue list") printf '%s\n' "${GH_ISSUES:-[]}" ;;
  "pr list"|"run list") echo '[]' ;;
  *) echo "https://github.com/acme/widget/issues/99" ;;
esac
SH
chmod +x "$TMP/bin/gh"; export TW_GH="$TMP/bin/gh" GH_LOG="$TMP/gh.log"
rm -f docs/tasks/*; mk T-1 TODO "" none "$GOOD"; mk T-2 TODO "" none "$GOOD"; mk T-3 TODO "" none "$GOOD"
sedi 's/^depends_on: \[\]/depends_on: [T-1]/' docs/tasks/T-3.md
none T-1 >/dev/null; none T-3 >/dev/null
sync() { save; git update-ref refs/remotes/origin/main HEAD; }
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main; sync
start() { : > "$GH_LOG"; out="$(python3 "$S" issues "$@" --start --project . 2>&1)"; rc=$?; made="$(grep -c 'issue create' "$GH_LOG")"; }
start T-1 T-2; expect_rc "one task not ready: nothing is labelled" "4 0" "$rc $made"
case "$out" in *"T-2 is not ready: no readiness check"*) ok "the refusal names the task and what is missing" ;; *) bad "the refusal names the task" "$out" ;; esac
start T-3; expect_rc "a dependency nobody queued" "4 0" "$rc $made"
start T-3 T-1; expect_rc "a dependency behind it in the list" "4 0" "$rc $made"
start T-1 T-3; expect_rc "ready, in order: the queue starts" "0 2" "$rc $made"
none T-2 >/dev/null; start T-2; expect_rc "a check that is not committed" "4 0" "$rc $made"
rm -f docs/tasks/T-2.ready.json
GH_ISSUES='[{"number":8,"title":"T-2: by hand","labels":[{"name":"teamwright"}],"url":"u8","comments":[]}]' \
  python3 "$B" --json --project . | python3 -c 'import json,sys; i=json.load(sys.stdin)["items"]; sys.exit(not any(x["kind"]=="not-ready" and x["tasks"]==["T-2"] for x in i))' \
  && ok "a label set by hand on a task that is not ready shows in blockers" || bad "a label set by hand shows in blockers"
finish
