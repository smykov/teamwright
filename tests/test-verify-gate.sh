#!/usr/bin/env bash
# Regression: verify-gate.sh (+ journal.sh logging verify records).
# A task reaches VERIFIED / DONE only with a fresh PASS record of the running system,
# of the kind its `surface` needs; records are append-only.
. "$(dirname "$0")/lib.sh"
echo "verify-gate"
GATE="$HOOKS/verify-gate.sh"
JOURNAL="$HOOKS/journal.sh"
P="$TMP/proj"; mkdir -p "$P/docs/tasks" "$P/src" "$P/reports"
export CLAUDE_PROJECT_DIR="$P"
S=sess-1
VAL=(@agent_id=a-val @agent_type=task-validator)
DEV=(@agent_id=a-dev @agent_type=developer)
OTHER=(@agent_id=a-qa @agent_type=test-writer)
run() { hook_json "$@" | bash "$GATE"; }
tf() { echo "$P/docs/tasks/$1.md"; }
vd() { echo "$P/docs/tasks/$1.verify"; }
touch "$P/reports/junit.xml"; mkdir -p "$P/playwright-report"

git -C "$P" init -q -b main .
commit() {  # commit MSG FILE : change FILE and commit it
  echo "$RANDOM" >> "$P/$2"; git -C "$P" add "$2"; git -C "$P" commit -q -m "$1"
  git -C "$P" rev-parse HEAD
}
C0="$(commit "chore: scaffold" src/base.txt)"

# vtask ID STATUS SURFACE [DEPLOYS] [EXCEPTION]
vtask() {
  cat > "$(tf "$1")" <<EOF
---
id: $1
title: sample
type: bug
status: $2
deploys: ${4:-true}
${3:+surface: $3}
verify_exception: "${5:-}"
analysis: skipped:trivial
---
## Acceptance
- [ ] Failure branch: empty header -> 400 with a field error

## Validation
EOF
}
# validate ID VERDICT WHO... : write the next acceptance verdict (validation record)
# through the gate; on allow the tool "runs". VALIDATOR_FIELD / VCOMMIT override fields.
xd() { echo "$P/docs/tasks/$1.validation"; }
validate() {
  local id="$1" v="$2" out content n; shift 2
  n=$(( $(find "$(xd "$id")" -maxdepth 1 -type f -name '*.md' 2>/dev/null | sed 's#.*/##' | grep -c '^[0-9]*\.md$') + 1 ))
  content="$(printf -- '---\ntask: %s\nround: %s\nverdict: %s\ncommit: %s\nvalidator: %s\n%b---\n## Acceptance checked\n- every item against evidence\n' \
    "$id" "$n" "$v" "${VCOMMIT:-$(git -C "$P" rev-parse HEAD)}" "${VALIDATOR_FIELD:-task-validator}" "${VMETHOD:+method: $VMETHOD\n}${VDEFECT:+defect: $VDEFECT\n}")"
  out="$(run Write "$S" "file_path=$(xd "$id")/$n.md" "content=$content" "$@")"
  if [ -z "$out" ]; then mkdir -p "$(xd "$id")"; printf '%s\n' "$content" > "$(xd "$id")/$n.md"; landed "$(xd "$id")/$n.md" "$@"; fi
  printf '%s' "$out"
}
# landed FILE WHO... : the Write ran - PostToolUse turns the gate's pending ledger line and stamp into evidence
landed() { local f="$1"; shift; hook_json Write "$S" "file_path=$f" @hook_event_name=PostToolUse "$@" | bash "$GATE" >/dev/null; }
# vtext ID N KIND RESULT COMMIT [VERIFIER] [TOOL] [EVIDENCE] [FAILURE-BRANCH-LINE]
vtext() {
  printf -- '---\ntask: %s\nround: %s\nkind: %s\n%scommand: make e2e\nenvironment: staging\ncommit: %s\nresult: %s\nevidence: %s\nverifier: %s\n---\n## Scenarios checked\n- Happy path: valid header -> 200\n%s\n' \
    "$1" "$2" "$3" "${7:+tool: $7
}" "$5" "$4" "${8:-reports/junit.xml}" "${6:-task-validator}" \
    "${9-- Failure branch: empty header -> 400, checked in the access log}"
}
# wv ID N KIND RESULT COMMIT [TOOL] WHO... : ask the gate; on allow, the tool "runs"
wv() {
  local id="$1" n="$2" kind="$3" res="$4" c="$5" tool="$6"; shift 6
  local verifier=main a
  for a in "$@"; do case "$a" in @agent_type=*) verifier="${a#@agent_type=}" ;; esac; done
  local content out
  content="$(vtext "$id" "$n" "$kind" "$res" "$c" "$verifier" "$tool")"
  out="$(run Write "$S" "file_path=$(vd "$id")/$n.md" "content=$content" "$@")"
  if [ -z "$out" ]; then mkdir -p "$(vd "$id")"; printf '%s\n' "$content" > "$(vd "$id")/$n.md"; landed "$(vd "$id")/$n.md" "$@"; fi
  printf '%s' "$out"
}
to() {  # to ID FROM TO
  run Edit "$S" "file_path=$(tf "$1")" "old_string=status: $2" "new_string=status: $3"
}

# ---- api surface: pass, fail ------------------------------------------------------
C1="$(commit "fix(api): T-1 reject empty header" src/api.txt)"
vtask T-1 DEPLOYED api
out="$(to T-1 DEPLOYED VERIFIED)"; expect_deny "VERIFIED without a verify record is denied" "$out" "no verify record"
out="$(to T-1 DEPLOYED DONE)"; expect_deny "DONE without a verify record is denied" "$out" "no verify record"
out="$(wv T-1 1 api PASS "$C1" "" "${VAL[@]}")"; expect_allow "api PASS record on the task's commit is accepted" "$out"
hook_json Write "$S" "file_path=$(vd T-1)/1.md" @hook_event_name=PostToolUse "${VAL[@]}" | bash "$JOURNAL"
if grep -q '"event": "verify_record".*"result": "PASS".*"task": "T-1"' "$P/.teamwright/logs/verify.jsonl" 2>/dev/null; then
  ok "journal logs the verify record creation"; else bad "journal logs the verify record creation"; fi
if grep -q 'make e2e' "$P/.teamwright/logs/verify.jsonl" 2>/dev/null; then
  bad "journal does not store the command"; else ok "journal does not store the command"; fi
out="$(to T-1 DEPLOYED VERIFIED)"; expect_allow "pass: DEPLOYED -> VERIFIED with a fresh api PASS" "$out"
vtask T-1 VERIFIED api
out="$(to T-1 VERIFIED DONE)"; expect_deny "VERIFIED -> DONE without an acceptance verdict is denied" "$out" "acceptance verdict PASS"
validate T-1 PASS "${VAL[@]}" >/dev/null
out="$(to T-1 VERIFIED DONE)"; expect_allow "pass: VERIFIED -> DONE still fresh, acceptance PASS" "$out"

C2="$(commit "fix(api): T-2 retry on timeout" src/retry.txt)"
vtask T-2 DEPLOYED api
wv T-2 1 api FAIL "$C2" "" "${VAL[@]}" >/dev/null
out="$(to T-2 DEPLOYED VERIFIED)"; expect_deny "fail: latest FAIL record denies VERIFIED" "$out" "VERIFY_FAIL"
out="$(to T-2 DEPLOYED DONE)"; expect_deny "fail: latest FAIL record denies DONE" "$out" "VERIFY_FAIL"
out="$(to T-2 DEPLOYED VERIFY_FAIL)"; expect_allow "moving to VERIFY_FAIL is allowed" "$out"
out="$(wv T-2 2 api PASS "$C2" "" "${VAL[@]}")"; expect_allow "a re-run is the next round" "$out"
out="$(to T-2 DEPLOYED VERIFIED)"; expect_allow "later PASS round supersedes the FAIL" "$out"

# ---- append-only -------------------------------------------------------------------
out="$(run Edit "$S" "file_path=$(vd T-2)/1.md" "old_string=result: FAIL" "new_string=result: PASS" "${VAL[@]}")"
expect_deny "editing an existing round is denied" "$out" "append-only"
out="$(run Write "$S" "file_path=$(vd T-2)/2.md" "content=$(vtext T-2 2 api PASS "$C2")" "${VAL[@]}")"
expect_deny "overwriting an existing round is denied" "$out" "append-only"
# gate-first too: an edited record keeps no stamp, nothing proves who wrote it
printf 'version: 1\nmode: gate-first\n' > "$P/.teamwright/config.yml"
out="$(run Edit "$S" "file_path=$(vd T-2)/1.md" "old_string=result: FAIL" "new_string=result: PASS" "${VAL[@]}")"
expect_deny "gate-first: editing an existing verify round is still denied" "$out" "append-only"
out="$(run Write "$S" "file_path=$(xd T-1)/1.md" "content=x" "${VAL[@]}")"
expect_deny "gate-first: rewriting an acceptance verdict is still denied" "$out" "append-only"
rm -f "$P/.teamwright/config.yml"
out="$(run Write "$S" "file_path=$(vd T-2)/5.md" "content=$(vtext T-2 5 api PASS "$C2")" "${VAL[@]}")"
expect_deny "skipping rounds is denied" "$out" "next verify round"
out="$(run Bash "$S" "command=printf 'result: PASS' > docs/tasks/T-2.verify/3.md")"
expect_deny "shell write of a verify record is denied" "$out" "Edit/Write"
out="$(run Bash "$S" "command=sed -i s/FAIL/PASS/ docs/tasks/T-2.verify/1.md")"
expect_deny "in-place shell edit of a verify record is denied" "$out" "Edit/Write"
out="$(run Bash "$S" "command=cat docs/tasks/T-2.verify/1.md")"
expect_allow "reading verify records via shell is allowed" "$out"
sedi 's/^result: FAIL/result: PASS/' "$(vd T-2)/1.md"
sedi 's/^result: PASS/result: FAIL/' "$(vd T-2)/2.md"
sedi 's/^result: FAIL/result: PASS/' "$(vd T-2)/2.md"
sedi 's/^kind: api/kind: smoke/' "$(vd T-2)/2.md"
out="$(to T-2 DEPLOYED VERIFIED)"; expect_deny "a record changed around the gate is denied" "$out" "changed after"

# ---- record content ----------------------------------------------------------------
vtask T-9 DEPLOYED api
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS "$C0" task-validator "" reports/junit.xml "")" "${VAL[@]}")"
expect_deny "record without a failure-branch line is denied" "$out" "Failure branch"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS "$C0" task-validator "" reports/missing.xml)" "${VAL[@]}")"
expect_deny "evidence path that does not exist is denied" "$out" "does not exist"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS "$C0" developer)" "${VAL[@]}")"
expect_deny "verifier not matching the writer is denied" "$out" "does not match"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS "$C0" human:alex)" "${VAL[@]}")"
expect_deny "an agent cannot write a human verifier marker" "$out" "human"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS deadbeef1)" "${VAL[@]}")"
expect_deny "a commit that does not resolve is denied" "$out" "does not resolve"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 e2e PASS "$C0")" "${VAL[@]}")"
expect_deny "unknown kind is denied" "$out" "kind"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api OK "$C0")" "${VAL[@]}")"
expect_deny "result outside PASS | FAIL is denied" "$out" "result"
out="$(run Write "$S" "file_path=$(vd T-9)/1.md" "content=$(vtext T-9 1 api PASS "$C0" task-validator "" "https://ci.example.invalid/artifacts/1")" "${VAL[@]}")"
expect_allow "a CI artifact URL is accepted as evidence" "$out"

# ---- manual ------------------------------------------------------------------------
C3="$(commit "feat: T-3 printer driver" src/printer.txt)"
vtask T-3 DEPLOYED api
out="$(wv T-3 1 manual PASS "$C3" "" "${VAL[@]}")"
expect_deny "manual record without verify_exception is denied" "$out" "verify_exception"
mkdir -p "$(vd T-3)"; vtext T-3 1 manual PASS "$C3" human:alex > "$(vd T-3)/1.md"
out="$(to T-3 DEPLOYED VERIFIED)"; expect_deny "manual-only verification without an exception is denied at the transition" "$out" "verify_exception"
rm -rf "$(vd T-3)"
vtask T-3 DEPLOYED api "" "prints on paper; no driver emulator exists"
mkdir -p "$P/.teamwright/sessions"; echo "$S:a-dev" > "$P/.teamwright/sessions/T-3.dev"
out="$(wv T-3 1 manual PASS "$C3" "" "${DEV[@]}")"; expect_allow "manual record with an exception is accepted" "$out"
out="$(to T-3 DEPLOYED VERIFIED)"; expect_deny "implementer as the only manual verifier is denied" "$out" "second pair of eyes"
out="$(wv T-3 2 manual PASS "$C3" "" "${OTHER[@]}")"; expect_allow "second manual check by another agent" "$out"
out="$(to T-3 DEPLOYED VERIFIED)"; expect_allow "manual with exception, checked by a non-implementer, passes" "$out"

# ---- freshness ----------------------------------------------------------------------
C4="$(commit "fix: T-4 trim input" src/trim.txt)"
vtask T-4 DEPLOYED api
wv T-4 1 api PASS "$C4" "" "${VAL[@]}" >/dev/null
C4b="$(commit "fix: T-4 trim unicode spaces too" src/trim.txt)"
out="$(to T-4 DEPLOYED VERIFIED)"; expect_deny "stale: code changed after the verified commit" "$out" "stale"
commit "docs: T-4 note" docs/tasks/T-4.notes.md >/dev/null
wv T-4 2 api PASS "$C4b" "" "${VAL[@]}" >/dev/null
commit "feat: T-5 unrelated" src/other.txt >/dev/null
out="$(to T-4 DEPLOYED VERIFIED)"; expect_allow "fresh: later commits of other tasks or task docs do not stale it" "$out"

vtask T-6 DEPLOYED api
wv T-6 1 api PASS "$C0" "" "${VAL[@]}" >/dev/null
out="$(to T-6 DEPLOYED VERIFIED)"; expect_deny "no commit names the task: an old commit is not enough" "$out" "not HEAD"
wv T-6 2 api PASS "$(git -C "$P" rev-parse HEAD)" "" "${VAL[@]}" >/dev/null
out="$(to T-6 DEPLOYED VERIFIED)"; expect_allow "no commit names the task: a HEAD record passes" "$out"

git -C "$P" checkout -q -b side "$C0"; CS="$(commit "fix: T-7 side branch" src/side.txt)"; git -C "$P" checkout -q main
vtask T-7 DEPLOYED api
wv T-7 1 api PASS "$CS" "" "${VAL[@]}" >/dev/null
out="$(to T-7 DEPLOYED VERIFIED)"; expect_deny "verified commit outside the current history is denied" "$out" "not in the current history"

# ---- surfaces -------------------------------------------------------------------------
H="$(git -C "$P" rev-parse HEAD)"
vtask T-10 DEPLOYED ui
wv T-10 1 api PASS "$H" "" "${VAL[@]}" >/dev/null
out="$(to T-10 DEPLOYED VERIFIED)"; expect_deny "ui surface: an api record is not enough" "$out" "kind ui"
out="$(wv T-10 2 ui PASS "$H" "" "${VAL[@]}")"; expect_deny "ui record without tool is denied" "$out" "tool"
out="$(wv T-10 2 ui PASS "$H" maestro "${VAL[@]}")"; expect_allow "ui record with a mobile tool is accepted" "$out"
out="$(to T-10 DEPLOYED VERIFIED)"; expect_allow "ui surface passes with a ui record" "$out"

vtask T-11 DEPLOYED both
wv T-11 1 ui PASS "$H" playwright "${VAL[@]}" >/dev/null
out="$(to T-11 DEPLOYED VERIFIED)"; expect_deny "both: a ui record alone is not enough" "$out" "kind api"
wv T-11 2 api PASS "$H" "" "${VAL[@]}" >/dev/null
out="$(to T-11 DEPLOYED VERIFIED)"; expect_allow "both: one api and one ui record pass" "$out"
wv T-11 3 ui FAIL "$H" playwright "${VAL[@]}" >/dev/null
out="$(to T-11 DEPLOYED VERIFIED)"; expect_deny "both: a later ui FAIL denies" "$out" "VERIFY_FAIL"

vtask T-12 CODE_COMPLETE none false
out="$(to T-12 CODE_COMPLETE DONE)"; expect_deny "none + deploys false: DONE still needs the acceptance verdict" "$out" "no validation record"
out="$(validate T-12 PASS "${DEV[@]}")"; expect_deny "a developer cannot write the acceptance verdict" "$out" "written by a fresh task-validator"
out="$(validate T-12 PASS @session_id=x)"; expect_deny "the main session cannot write the acceptance verdict" "$out" "main session"
mkdir -p "$P/.teamwright"; [ -f "$P/.teamwright/config.yml" ] && cp "$P/.teamwright/config.yml" "$TMP/cfg.keep"
printf 'version: 1\ntools:\n  context: serena\n' > "$P/.teamwright/config.yml"
out="$(validate T-12 PASS "${VAL[@]}")"; expect_deny "acceptance record needs context_tool where a provider is named" "$out" "context_tool"
rm -f "$P/.teamwright/config.yml"; [ -f "$TMP/cfg.keep" ] && cp "$TMP/cfg.keep" "$P/.teamwright/config.yml"
out="$(VALIDATOR_FIELD=main validate T-12 PASS "${VAL[@]}")"; expect_deny "validator field must name task-validator" "$out" "validator: task-validator"
out="$(VCOMMIT=deadbeef validate T-12 PASS "${VAL[@]}")"; expect_deny "a commit that does not resolve is denied" "$out" "does not resolve"
out="$(validate T-12 FAIL "${VAL[@]}")"; expect_allow "task-validator writes a FAIL verdict" "$out"
out="$(to T-12 CODE_COMPLETE DONE)"; expect_deny "latest verdict FAIL denies DONE" "$out" "is FAIL"
out="$(run Write "$S" "file_path=$(xd T-12)/1.md" "content=x" "${VAL[@]}")"; expect_deny "an earlier verdict cannot be rewritten" "$out" "append-only"
out="$(run Bash "$S" "command=sed -i s/FAIL/PASS/ docs/tasks/T-12.validation/1.md")"; expect_deny "shell writes to validation records are denied" "$out" "never by shell commands"
validate T-12 PASS "${VAL[@]}" >/dev/null
out="$(to T-12 CODE_COMPLETE DONE)"; expect_allow "none + deploys false: DONE with acceptance PASS, no verify record" "$out"
# two FAILs in a row: the third round is a sweep or NEEDS_OWNER (#5)
vtask T-31 CODE_COMPLETE none false
validate T-31 FAIL "${VAL[@]}" >/dev/null; validate T-31 FAIL "${VAL[@]}" >/dev/null
out="$(validate T-31 PASS "${VAL[@]}")"; expect_deny "after two FAILs a third sample is refused" "$out" "method: sweep"
out="$(VMETHOD=sample validate T-31 FAIL "${VAL[@]}")"; expect_deny "an explicit sample is refused too" "$out" "method: sweep"
out="$(VMETHOD=bogus validate T-31 PASS "${VAL[@]}")"; expect_deny "an unknown method is refused" "$out" "sample | sweep"
out="$(validate T-31 NEEDS_OWNER "${VAL[@]}")"; expect_allow "escalation to the owner is allowed" "$out"
vtask T-32 CODE_COMPLETE none false
validate T-32 FAIL "${VAL[@]}" >/dev/null; validate T-32 FAIL "${VAL[@]}" >/dev/null
out="$(VMETHOD=sweep validate T-32 PASS "${VAL[@]}")"; expect_allow "a sweep after two FAILs is accepted" "$out"
vtask T-33 CODE_COMPLETE none false
validate T-33 FAIL "${VAL[@]}" >/dev/null; validate T-33 PASS "${VAL[@]}" >/dev/null; validate T-33 FAIL "${VAL[@]}" >/dev/null
out="$(validate T-33 PASS "${VAL[@]}")"; expect_allow "FAIL, PASS, FAIL is not two in a row: a sample is fine" "$out"
# two sweep rounds with FAIL: the next verdict is NEEDS_OWNER, not a third sweep (#5)
vtask T-34 CODE_COMPLETE none false
validate T-34 FAIL "${VAL[@]}" >/dev/null; validate T-34 FAIL "${VAL[@]}" >/dev/null
VMETHOD=sweep validate T-34 FAIL "${VAL[@]}" >/dev/null
out="$(VMETHOD=sweep validate T-34 FAIL "${VAL[@]}")"; expect_allow "a second failing sweep is recorded" "$out"
out="$(VMETHOD=sweep validate T-34 FAIL "${VAL[@]}")"; expect_deny "a third sweep after two failing sweeps is refused" "$out" "verdict: NEEDS_OWNER"
out="$(VMETHOD=sweep validate T-34 PASS "${VAL[@]}")"; expect_deny "a PASS after two failing sweeps is refused too" "$out" "two sweep rounds with FAIL"
out="$(VMETHOD=sweep validate T-34 NEEDS_OWNER "${VAL[@]}")"; expect_allow "NEEDS_OWNER after two failing sweeps is accepted" "$out"
out="$(validate T-34 PASS "${VAL[@]}")"; expect_allow "after the owner's decision the count starts again" "$out"
vtask T-35 CODE_COMPLETE none false
VMETHOD=sweep validate T-35 FAIL "${VAL[@]}" >/dev/null; validate T-35 PASS "${VAL[@]}" >/dev/null
VMETHOD=sweep validate T-35 FAIL "${VAL[@]}" >/dev/null
out="$(VMETHOD=sweep validate T-35 FAIL "${VAL[@]}")"; expect_allow "a PASS between failing sweeps resets the count" "$out"
# process.verify.acceptance_rounds: a FAIL needs a behaviour defect; after N FAILs, PASS or NEEDS_OWNER (#56)
[ -f "$P/.teamwright/config.yml" ] && cp "$P/.teamwright/config.yml" "$TMP/cfg.keep2"
printf 'version: 1\nprocess:\n  verify:\n    acceptance_rounds: 1\n' > "$P/.teamwright/config.yml"
vtask T-36 CODE_COMPLETE none false
out="$(validate T-36 FAIL "${VAL[@]}")"; expect_deny "acceptance_rounds: a FAIL without a behaviour defect is refused" "$out" "defect: behaviour"
out="$(VDEFECT="test gap only" validate T-36 FAIL "${VAL[@]}")"; expect_deny "acceptance_rounds: a test gap is not a defect" "$out" "follow-ups"
out="$(VDEFECT="behaviour - empty header returns 200, not 400" validate T-36 FAIL "${VAL[@]}")"; expect_allow "acceptance_rounds: a FAIL with a behaviour defect is recorded" "$out"
out="$(VDEFECT="behaviour - another one" validate T-36 FAIL "${VAL[@]}")"; expect_deny "acceptance_rounds 1: a second FAIL is refused" "$out" "verdict: NEEDS_OWNER"
out="$(validate T-36 NEEDS_OWNER "${VAL[@]}")"; expect_allow "acceptance_rounds: NEEDS_OWNER after the limit is accepted" "$out"
out="$(VDEFECT="behaviour - after the owner's decision" validate T-36 FAIL "${VAL[@]}")"; expect_allow "acceptance_rounds: the owner's decision starts the count again" "$out"
vtask T-37 CODE_COMPLETE none false
validate T-37 PASS "${VAL[@]}" >/dev/null; out="$(validate T-37 PASS "${VAL[@]}")"; expect_allow "acceptance_rounds: PASS needs no defect" "$out"
rm -f "$P/.teamwright/config.yml"; [ -f "$TMP/cfg.keep2" ] && cp "$TMP/cfg.keep2" "$P/.teamwright/config.yml"
vtask T-38 CODE_COMPLETE none false
out="$(validate T-38 FAIL "${VAL[@]}")"; expect_allow "setting off: a FAIL needs no defect field" "$out"
vtask T-17 CODE_COMPLETE none false
mkdir -p "$(xd T-17)"; printf -- '---\ntask: T-17\nround: 1\nverdict: PASS\ncommit: %s\nvalidator: task-validator\n---\n' "$(git -C "$P" rev-parse HEAD)" > "$(xd T-17)/1.md"
out="$(to T-17 CODE_COMPLETE DONE)"; expect_deny "a PASS verdict not written through the gate does not count" "$out" "validation.jsonl"
vtask T-18 CODE_COMPLETE none false
validate T-18 PASS "${VAL[@]}" >/dev/null; validate T-18 FAIL "${VAL[@]}" >/dev/null; rm "$(xd T-18)/2.md"
out="$(to T-18 CODE_COMPLETE DONE)"; expect_deny "deleting a later FAIL does not bring back the earlier PASS" "$out" "file is gone"
vtask T-13 CODE_COMPLETE none true
out="$(to T-13 CODE_COMPLETE DONE)"; expect_deny "none + deploys true still needs a record" "$out" "no verify record"
wv T-13 1 smoke PASS "$H" "" "${VAL[@]}" >/dev/null
validate T-13 PASS "${VAL[@]}" >/dev/null
out="$(to T-13 CODE_COMPLETE DONE)"; expect_allow "none + deploys true: a smoke record passes" "$out"
vtask T-14 CODE_COMPLETE api false
out="$(to T-14 CODE_COMPLETE DONE)"; expect_deny "deploys false with an api surface still needs a record" "$out" "no verify record"
vtask T-15 DEPLOYED
out="$(to T-15 DEPLOYED VERIFIED)"; expect_deny "task without surface is denied" "$out" "surface"

# ---- a person's record, other events ----------------------------------------------------
vtask T-16 DEPLOYED api
mkdir -p "$(vd T-16)"; vtext T-16 1 api PASS "$H" human:alex > "$(vd T-16)/1.md"
out="$(to T-16 DEPLOYED VERIFIED)"; expect_allow "a person's committed record (verifier: human:<name>) counts" "$out"
out="$(to T-16 DEPLOYED CODE_COMPLETE)"; expect_allow "other transitions are not this gate's business" "$out"
out="$(hook_json Edit "$S" "file_path=$(tf T-16)" @hook_event_name=PostToolUse | bash "$GATE")"
expect_allow "PostToolUse events are ignored" "$out"
# every denial / warning lands in gates.jsonl (metrics: how often each gate fired)
GL="$P/.teamwright/logs/gates.jsonl"; rm -f "$GL"
vtask T-20 CODE_COMPLETE none false
to T-20 CODE_COMPLETE DONE >/dev/null
expect_rc "a denial is journaled in gates.jsonl" "verify-gate deny T-20" \
  "$(python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).read().splitlines()[-1]); print(r["gate"], r["decision"], r["reason"].split()[2])' "$GL")"
printf 'version: 1\nmode: gate-first\n' > "$P/.teamwright/config.yml"
out="$(to T-20 CODE_COMPLETE DONE)"
printf '%s' "$out" | grep -q "gate-first" && ok "gate-first: a warning, not a denial" || bad "gate-first: a warning, not a denial" "$out"
expect_rc "a warning is journaled as warn" warn \
  "$(python3 -c 'import json,sys; print(json.loads(open(sys.argv[1]).read().splitlines()[-1])["decision"])' "$GL")"
rm -f "$P/.teamwright/config.yml"

# stale acceptance: the task's code changed after the PASS
vtask T-21 CODE_COMPLETE none false
validate T-21 PASS "${VAL[@]}" >/dev/null
commit "fix(core): T-21 rework after reopening" src/t21.txt >/dev/null
out="$(to T-21 CODE_COMPLETE DONE)"; expect_deny "an acceptance PASS older than the task's last code commit does not count" "$out" "stale"
validate T-21 PASS "${VAL[@]}" >/dev/null
out="$(to T-21 CODE_COMPLETE DONE)"; expect_allow "a new acceptance round for the current code passes" "$out"
# committing the records themselves does not make the verdict stale
vtask T-23 CODE_COMPLETE none false
validate T-23 PASS "${VAL[@]}" >/dev/null
git -C "$P" add docs/tasks >/dev/null && git -C "$P" commit -qm "docs(task): T-23 acceptance PASS"
out="$(to T-23 CODE_COMPLETE DONE)"; expect_allow "records committed after the verdict keep it fresh (no code commit names the task)" "$out"
# a decision or open question naming the task is a record, not code
vtask T-24 CODE_COMPLETE none false
validate T-24 PASS "${VAL[@]}" >/dev/null
commit "docs(decisions): #9 T-24 scope note" docs/decisions.md >/dev/null
commit "docs: OQ-3 raised by T-24" docs/open-questions.md >/dev/null
out="$(to T-24 CODE_COMPLETE DONE)"; expect_allow "a decision commit naming the task keeps the acceptance PASS fresh" "$out"
commit "docs: T-24 user guide" docs/guide.md >/dev/null
out="$(to T-24 CODE_COMPLETE DONE)"; expect_deny "other docs naming the task still count as a change" "$out" "stale"
# ---- B2: committed stamps stand in for the ledgers on a fresh checkout ---------------
C60="$(commit "fix(api): T-60 the stamp case" src/stamp.txt)"
vtask T-60 DEPLOYED api
wv T-60 1 api PASS "$C60" "" "${VAL[@]}" >/dev/null
validate T-60 PASS "${VAL[@]}" >/dev/null
[ -f "$(vd T-60)/1.gate.json" ] && [ -f "$(xd T-60)/1.gate.json" ] && ok "verify and validation records get a stamp" || bad "verify and validation records get a stamp"
mv "$P/.teamwright" "$TMP/vg-state"
out="$(to T-60 DEPLOYED DONE)"; expect_allow "fresh checkout: DONE is checked against the stamps" "$out"
echo "edited" >> "$(xd T-60)/1.md"
out="$(to T-60 DEPLOYED DONE)"; expect_deny "a validation record edited after its stamp does not count" "$out" "not written by task-validator"
rm -f "$(xd T-60)/1.gate.json" "$(xd T-60)/1.md"; validate T-60 PASS "${VAL[@]}" >/dev/null
echo "changed" >> "$(vd T-60)/1.md"
out="$(to T-60 DEPLOYED DONE)"; expect_deny "a verify record edited after its stamp does not count" "$out" "not written through the gate"
rm -rf "$P/.teamwright"; mv "$TMP/vg-state" "$P/.teamwright"
# N1: a verify / acceptance record copied from another task does not count there
grep -q '"task": "T-60"' "$(xd T-60)/1.gate.json" && grep -q '"path": "docs/tasks/T-60.validation/1.md"' "$(xd T-60)/1.gate.json" \
  && ok "validation stamps name their task and record" || bad "validation stamps name their task and record"
vtask T-61 DEPLOYED none false
mkdir -p "$(xd T-61)"; cp "$(xd T-60)/1.md" "$(xd T-60)/1.gate.json" "$(xd T-61)/"
out="$(to T-61 DEPLOYED DONE)"; expect_deny "with the ledger: T-60's acceptance copied to T-61 does not count" "$out" "copied from another task"
mv "$P/.teamwright" "$TMP/vg-state"
out="$(to T-61 DEPLOYED DONE)"; expect_deny "fresh checkout: T-60's acceptance copied to T-61 does not count" "$out" "copied from another task"
sed 's/^task: T-60$/task: T-61/' "$(xd T-60)/1.md" > "$(xd T-61)/1.md"
python3 - "$(xd T-61)/1.gate.json" "$(xd T-61)/1.md" <<'PY'
import hashlib, json, sys
st = json.load(open(sys.argv[1])); text = open(sys.argv[2]).read()
st["sha256"] = hashlib.sha256((text.rstrip("\n") + "\n").encode()).hexdigest()
json.dump(st, open(sys.argv[1], "w"))
PY
out="$(to T-61 DEPLOYED DONE)"; expect_deny "fresh checkout: a re-hashed copy still names T-60's record" "$out" "not written by task-validator"
rm -rf "$P/.teamwright"; mv "$TMP/vg-state" "$P/.teamwright"
# N2: where the task's ledger exists it alone decides - a scripted stamp does not count
vtask T-62 DEPLOYED none false
validate T-62 FAIL "${VAL[@]}" >/dev/null
printf -- '---\ntask: T-62\nround: 2\nverdict: PASS\ncommit: %s\nvalidator: task-validator\n---\nok\n' "$(git -C "$P" rev-parse HEAD)" > "$(xd T-62)/2.md"
python3 - "$HOOKS" "$P" "$(git -C "$P" rev-parse HEAD)" <<'PY'
import sys; sys.path.insert(0, sys.argv[1]); import _hookio as io
rel = "docs/tasks/T-62.validation/2.md"; text = open(sys.argv[2] + "/" + rel).read()
io.write_stamp(sys.argv[2], rel, dict(session_id="sess-1", agent_id="a-val", agent_type="task-validator",
                                      gate="validation", verdict="PASS", commit=sys.argv[3]), text)
PY
out="$(to T-62 DEPLOYED DONE)"; expect_deny "a scripted stamp does not count where the validation ledger exists" "$out" "not written by task-validator"
# minor: a record write the gate allowed but that never landed leaves no evidence behind
vtask T-63 DEPLOYED none false
validate T-63 PASS "${VAL[@]}" >/dev/null
c63="$(printf -- '---\ntask: T-63\nround: 2\nverdict: FAIL\ncommit: %s\nvalidator: task-validator\n---\nx\n' "$(git -C "$P" rev-parse HEAD)")"
out="$(run Write "$S" "file_path=$(xd T-63)/2.md" "content=$c63" "${VAL[@]}")"
expect_allow "the gate lets round 2 through (then the write is cancelled)" "$out"
[ ! -f "$(xd T-63)/2.gate.json" ] && ok "no stamp before the write lands" || bad "no stamp before the write lands"
out="$(to T-63 DEPLOYED DONE)"; expect_allow "a cancelled write neither blocks DONE nor leaves a ledger line" "$out"
cp "$(xd T-63)/1.gate.json" "$(xd T-63)/3.gate.json"
out="$(to T-63 DEPLOYED DONE)"; expect_allow "an orphan stamp (no record) is ignored" "$out"
[ ! -f "$(xd T-63)/3.gate.json" ] && ok "and removed by the gate" || bad "and removed by the gate"
# minor: an acceptance verdict written before 0.12 (no stamp) counts on a fresh checkout
V="$TMP/vlegacy"; mkdir -p "$V/docs/tasks/T-1.validation" "$V/.teamwright" "$V/src"; git -C "$V" init -q -b main .
vkit() { printf '{"@kit": {"plugin": "teamwright@teamwright", "version": "%s"}}\n' "$1" > "$V/.teamwright/installed.json"; git -C "$V" add -A; git -C "$V" commit -qm "chore: kit $1"; }
vkit 0.11.0
echo x > "$V/src/a.txt"; git -C "$V" add -A; git -C "$V" commit -qm "feat(core): T-1 the change"
VC="$(git -C "$V" rev-parse HEAD)"
P_SAVE="$P"; P="$V"; vtask T-1 DEPLOYED none false; P="$P_SAVE"
printf -- '---\ntask: T-1\nround: 1\nverdict: PASS\ncommit: %s\nvalidator: task-validator\n---\nok\n' "$VC" > "$V/docs/tasks/T-1.validation/1.md"
git -C "$V" add -A; git -C "$V" commit -qm "docs(task): T-1 acceptance PASS"
vkit 0.12.0
out="$(CLAUDE_PROJECT_DIR="$V" run Edit "$S" "file_path=$V/docs/tasks/T-1.md" "old_string=status: DEPLOYED" "new_string=status: DONE")"
expect_allow "an acceptance PASS committed before the upgrade to 0.12, no stamp: recognised" "$out"
echo "later" >> "$V/docs/tasks/T-1.validation/1.md"
out="$(CLAUDE_PROJECT_DIR="$V" run Edit "$S" "file_path=$V/docs/tasks/T-1.md" "old_string=status: DEPLOYED" "new_string=status: DONE")"
expect_deny "the legacy verdict edited in the tree: not recognised" "$out" "not written by task-validator"
# a mutant catalog per area the failure branches touch (#84)
CFG_SAVE="$(cat "$P/.teamwright/config.yml" 2>/dev/null)"; mkdir -p "$P/.teamwright"
printf 'version: 1\nareas:\n  - name: app\n    source_dirs: [app]\n  - name: core\n    source_dirs: [app/native]\n    workdir: core\n' > "$P/.teamwright/config.yml"
branches() {  # branches ID HEADER ROW... : the task with a ### Failure branches table
  local id="$1" h="$2" r; shift 2; vtask "$id" CODE_COMPLETE none false
  { printf '\n## Tests\n\n### Failure branches\n%s\n|---|---|---|---|\n' "$h"; for r in "$@"; do printf '%s\n' "$r"; done; } >> "$(tf "$id")"
}
cat_of() { mkdir -p "$P/docs/tasks/$1.mutants"; echo x > "$P/docs/tasks/$1.mutants/01-a.mutant"; }
H='| Guarantee (Acceptance line) | Test | Mutation (file::symbol, change) | Result |'
APP='| empty name | t::a | `app/form.dart::save` — guard dropped | killed |'
CORE='| disk full | t::b | app/native/db.rs::write — error swallowed | killed |'
branches T-70 "$H" "$APP" "$CORE"; cat_of T-70.app
out="$(validate T-70 PASS "${VAL[@]}")"; expect_deny "two areas, one catalog: acceptance PASS refused, the missing area and command named" "$out" "scripts/tw-mutants core T-70"
expect_deny "the refusal names the branch without a catalog" "$out" "disk full"
out="$(validate T-70 FAIL "${VAL[@]}")"; expect_allow "two areas, one catalog: a FAIL is still recorded" "$out"
mkdir -p "$P/docs/tasks/T-70.core.mutants"
out="$(validate T-70 PASS "${VAL[@]}")"; expect_deny "an empty catalog directory does not count" "$out" "area \`core\`"
cat_of T-70.core
out="$(validate T-70 PASS "${VAL[@]}")"; expect_allow "two areas, two catalogs: PASS" "$out"
branches T-71 "$H" "$APP" "$CORE"; cat_of T-71
out="$(validate T-71 PASS "${VAL[@]}")"; expect_deny "two areas, only the shared catalog: refused" "$out" "one-area task"
branches T-72 "$H" "$APP" "$APP"; cat_of T-72
out="$(validate T-72 PASS "${VAL[@]}")"; expect_allow "one area with the shared catalog: PASS, as before" "$out"
branches T-73 "$H" "$APP" '| gateway down | t::c | core/net.rs::send — retry dropped | not runnable locally: needs staging |'; cat_of T-73
out="$(validate T-73 PASS "${VAL[@]}")"; expect_allow "a branch not runnable locally asks for no catalog" "$out"
branches T-74 '| Guarantee | Area | Mutation | Result |' '| empty name | app | guard dropped | killed |' '| disk full | core | error swallowed | killed |'; cat_of T-74.app
out="$(validate T-74 PASS "${VAL[@]}")"; expect_deny "an Area column names the area" "$out" "tw-mutants core T-74"
branches T-75 "$H" '| a | t | the guard dropped | killed |' "$APP"
out="$(validate T-75 PASS "${VAL[@]}")"; expect_allow "a row that names no area asks for nothing" "$out"
if [ -n "$CFG_SAVE" ]; then printf '%s\n' "$CFG_SAVE" > "$P/.teamwright/config.yml"; else rm -f "$P/.teamwright/config.yml"; fi
out="$(printf '{bad' | bash "$GATE")"; expect_allow "garbage input fails open" "$out"
# an incident closes with its times, cause and postmortem (#61)
ivt() {  # ivt ID EXTRA-FRONT-MATTER POSTMORTEM
  vtask "$1" CODE_COMPLETE none false
  python3 - "$(tf "$1")" "$2" "$3" <<'PY'
import sys
p, front, pm = sys.argv[1:]
s = open(p).read().replace("type: bug\n", "type: incident\n" + front.replace("|", "\n") + "\n")
open(p, "w").write(s + ("\n## Postmortem\n\n" + pm.replace("|", "\n") + "\n" if pm else ""))
PY
  validate "$1" PASS "${VAL[@]}" >/dev/null
}
FRONT='detected_at: "2026-01-31T14:05Z"|restored_at: "2026-01-31T15:35+00:00"|severity: high|caused_by: T-1'
PM='- **Timeline**: 14:05 alert, 15:35 rolled back|- **Cause**: a null header|- **Why the gates missed it**: no test sent one|- **Follow-up**: F-007, P-031'
printf '| ID | Date |\n|---|---|\n| F-001 | <YYYY-MM-DD> |\n| F-007 | 2026-01-31 |\n' > "$P/docs/failures.md"
ivt T-61 "$FRONT" "$PM"
expect_allow "an incident with its times, cause and postmortem closes" "$(to T-61 CODE_COMPLETE DONE)"
ivt T-62 "$FRONT" ""
expect_deny "no postmortem: not DONE" "$(to T-62 CODE_COMPLETE DONE)" "**Why the gates missed it**"
ivt T-63 "${FRONT/restored_at: \"2026-01-31T15:35+00:00\"/restored_at: \"\"}" "$PM"
expect_deny "no restoration time: not DONE" "$(to T-63 CODE_COMPLETE DONE)" "restored_at"
ivt T-64 "${FRONT/15:35/13:35}" "$PM"
expect_deny "restored before it was detected: not DONE" "$(to T-64 CODE_COMPLETE DONE)" "earlier than"
ivt T-65 "$FRONT" "${PM/F-007/F-001}"
expect_deny "the template row of failures.md is not an entry" "$(to T-65 CODE_COMPLETE DONE)" "F-NNN"

finish
