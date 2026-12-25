#!/usr/bin/env bash
# Regression (#37): a stage that ends `Outcome: waiting-ci` leaves `ci_wait: <workflow>@<sha>` in
# the task's record. The router does not offer that task while the CI run is alive (no job runs
# for it; other work goes on), hands it back to its stage with the result once the run ended, and
# never waits on a run nobody can see. tw-github.py shows such a chain as waiting-ci, not stalled.
# GitHub is a fake gh that answers `run list` from $FAKE_RUNS.
. "$(dirname "$0")/lib.sh"
echo "ci wait (waiting-ci)"
NEXT="$KIT/scripts/tw-next.py"
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
[ -n "${GH_FAIL:-}" ] && { echo "$GH_FAIL" >&2; exit 1; }
case "$1 $2" in
  "run list") printf '%s\n' "${FAKE_RUNS:-[]}" ;;
  "issue list") printf '%s\n' "${FAKE_ISSUES:-[]}" ;;
  "pr list") echo '[]' ;;
  *) echo '[]' ;;
esac
SH
chmod +x "$TMP/bin/gh"
export TW_GH="$TMP/bin/gh"
SHA=0123456789abcdef0123456789abcdef01234567

P="$TMP/proj"; mkdir -p "$P/.teamwright" "$P/docs/tasks"; cd "$P" || exit 1
git init -q -b main .
git remote add origin https://github.com/acme/widget.git
printf '.teamwright/logs/\n.teamwright/current-task\n' > .gitignore
printf 'version: 1\nmode: gate-first\nareas:\n  - name: core\nprocess:\n  autonomy:\n    start: auto\n' > .teamwright/config.yml
mk() {  # mk ID STATUS [lines...]
  local id="$1" st="$2"; shift 2
  { echo "---"; echo "id: $id"; echo "title: task $id"; echo "type: feature"; echo "status: $st"
    echo "priority: P2"; echo "depends_on: []"; echo "deploys: false"; echo "surface: none"
    for l in "$@"; do echo "$l"; done; echo "---"; echo body; } > "docs/tasks/$id.md"
}
ANALYSIS='analysis: {root_cause: r, evidence: e, invariant: i, seam: "src/a.py", approach: a}'
mk T-1 IN_PROGRESS "stage: red-tests" "$ANALYSIS" "ci_wait: ci.yml@$SHA"
git add -A; git commit -qm init
run_json() {  # run_json STATUS CONCLUSION [SHA]
  printf '[{"databaseId":1,"status":"%s","conclusion":"%s","url":"https://ci/1","headSha":"%s","createdAt":"2026-01-01T00:00:00Z"}]' \
    "$1" "$2" "${3:-$SHA}"
}
r() { python3 "$NEXT" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); h=d['headless']; print($1)"; }

# ---- the run is alive: the task waits, no job runs for it ----
FAKE_RUNS="$(run_json in_progress "")"; export FAKE_RUNS
expect_rc "run alive: the router's answer is wait" "wait T-1" "$(r 'd["action"], d["task"]')"
expect_rc "run alive: no job runs" "False" "$(r 'h["run"]')"
r 'h["note"]' | grep -q "^waiting for CI" && ok "run alive: the note says why" || bad "run alive: the note says why" "$(r 'h["note"]')"
r 'd["reason"]' | grep -q "ci.yml at 0123456789 is running (https://ci/1)" && ok "run alive: the reason names the run" \
  || bad "run alive: the reason names the run" "$(r 'd["reason"]')"
out="$(python3 "$NEXT" --project . --brief --stage red-tests --task T-1)"
printf '%s' "$out" | python3 -c 'import json,sys; r=json.load(sys.stdin)["request"]; sys.exit(0 if not r["ok"] and "waiting for CI" in r["hint"] else 1)' \
  && ok "run alive: an explicit stage command is refused with the reason" || bad "run alive: an explicit stage command is refused with the reason" "$out"

# other work goes on meanwhile
mk T-2 TODO; ready T-2; git add -A; git commit -qm t2
expect_rc "run alive, another task ready: the job takes it" "True T-2 analyze" "$(r 'h["run"], h["task"], h["stage"]')"
git rm -q docs/tasks/T-2.md; git commit -qm "drop t2"

# ---- the run ended: the task goes back to its stage with the result ----
for c in "success success" "failure failure" "timed_out failure" "cancelled cancelled"; do
  set -- $c
  FAKE_RUNS="$(run_json completed "$1")"; export FAKE_RUNS
  expect_rc "run ended ($1): red-tests runs for T-1 with ci.state $2" "True red-tests T-1 $2" \
    "$(r 'h["run"], h["stage"], h["task"], d["candidates"][0]["ci"]["state"]')"
done
FAKE_RUNS="$(run_json completed success)"; export FAKE_RUNS
python3 "$NEXT" --project . --brief --stage red-tests | python3 -c 'import json,sys; c=json.load(sys.stdin)["request"]["candidates"][0]; sys.exit(0 if c["ci"]["url"]=="https://ci/1" and c["ci"]["sha"].startswith("0123456") else 1)' \
  && ok "the stage command's candidate carries the run" || bad "the stage command's candidate carries the run"

# ---- a run for another commit is not the one waited for (stale) ----
FAKE_RUNS="$(run_json completed success ffffffffffffffffffffffffffffffffffffffff)"; export FAKE_RUNS
expect_rc "only a run of another commit, record just committed: still waiting" "wait False" "$(r 'd["action"], h["run"]')"
echo "note" >> docs/tasks/T-1.md; git add -A
GIT_COMMITTER_DATE="2020-01-01T00:00:00Z" git commit -qm "the record, long ago"
expect_rc "no run listed long after the push: back to the stage as missing" "True red-tests missing" \
  "$(r 'h["run"], h["stage"], d["candidates"][0]["ci"]["state"]')"

# ---- gh cannot tell: never stuck ----
export GH_FAIL="gh auth login"
expect_rc "gh not logged in: back to the stage as unknown" "True red-tests unknown" \
  "$(r 'h["run"], h["stage"], d["candidates"][0]["ci"]["state"]')"
unset GH_FAIL
TW_GH="$TMP/bin/no-such-gh" python3 "$NEXT" --project . --json | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d["headless"]["run"] and d["candidates"][0]["ci"]["state"]=="unknown" else 1)' \
  && ok "gh not installed: back to the stage as unknown" || bad "gh not installed: back to the stage as unknown"

# ---- a malformed or empty field is no wait ----
mk T-1 IN_PROGRESS "stage: red-tests" "$ANALYSIS" "ci_wait: ci.yml"; git add -A; git commit -qm bad
FAKE_RUNS="$(run_json in_progress "")"; export FAKE_RUNS
expect_rc "malformed ci_wait: no wait, no ci" "continue False" "$(r 'd["action"], "ci" in d["candidates"][0]')"
mk T-1 IN_PROGRESS "stage: red-tests" "$ANALYSIS"; git add -A; git commit -qm cleared
expect_rc "ci_wait cleared: the stage runs" "continue True" "$(r 'd["action"], h["run"]')"

# ---- tw-github.py: a labelled chain waiting for CI is not stalled ----
mk T-1 IN_PROGRESS "stage: red-tests" "$ANALYSIS" "ci_wait: ci.yml@$SHA"; git add -A; git commit -qm wait
export FAKE_ISSUES='[{"number":1,"title":"T-1: waits","labels":[{"name":"teamwright"},{"name":"tw:implement"}],"url":"u1","comments":[]}]'
q() { python3 "$KIT/scripts/tw-github.py" --project . --json | python3 -c "import json,sys; d=json.load(sys.stdin); print($1)"; }
FAKE_RUNS="$(run_json in_progress "")"; export FAKE_RUNS
expect_rc "github: the CI run is alive: waiting-ci" "waiting-ci" "$(q 'd["issues"][0]["state"]')"
python3 "$KIT/scripts/tw-blockers.py" --project . --json | python3 -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if not [i for i in d["items"] if i["kind"]=="stalled"] else 1)' \
  && ok "blockers: a chain waiting for CI is not a blocker" || bad "blockers: a chain waiting for CI is not a blocker"
FAKE_RUNS="$(run_json completed failure)"; export FAKE_RUNS
expect_rc "github: the run ended and no stage runs: stalled" "stalled failure" "$(q 'd["issues"][0]["state"], d["issues"][0]["ci"]["state"]')"
finish
