#!/usr/bin/env bash
# Regression: owner-answer.sh - the person's answer to a question that names a task is
# recorded from the tool's result, and an agent cannot answer for the person (#94).
. "$(dirname "$0")/lib.sh"
echo "owner-answer"
HOOK="$HOOKS/owner-answer.sh"
P="$TMP/proj"; mkdir -p "$P/.teamwright"
export CLAUDE_PROJECT_DIR="$P"
LED="$P/.teamwright/sessions/owner-answers.jsonl"
# ask EVENT QUESTION ANSWER-IN-INPUT ANSWER-IN-RESULT : one AskUserQuestion event through the hook
ask() {
  python3 - "$@" <<'PY' | bash "$HOOK"
import json, sys
ev, q, given, got = sys.argv[1:5]
d = {"hook_event_name": ev, "tool_name": "AskUserQuestion", "session_id": "s1",
     "tool_input": {"questions": [{"question": q}]}}
if given:
    d["tool_input"]["answers"] = {q: given}
if ev == "PostToolUse":
    d["tool_response"] = {"questions": [{"question": q}], "answers": {q: got} if got else {}}
print(json.dumps(d))
PY
}
count() { if [ -f "$LED" ]; then wc -l < "$LED" | tr -d ' '; else echo 0; fi; }

expect_allow "asking a question is allowed" "$(ask PreToolUse "T-7: fix, cut scope or ship as is?" "" "")"
expect_deny "a call that carries its own answers is refused" "$(ask PreToolUse "T-7: ship as is?" "Ship as is" "")" "Only the person answers"
expect_rc "a refused call leaves no answer" 0 "$(count)"
ask PostToolUse "Which colour?" "" "Blue" >/dev/null
expect_rc "a question that names no task is not kept" 0 "$(count)"
ask PostToolUse "T-7: ship as is?" "Ship as is" "" >/dev/null
expect_rc "an answer only in the input is not the person's" 0 "$(count)"
ask PostToolUse "T-7 and T-12: fix, cut scope or ship as is?" "" "Ship as is" >/dev/null
expect_rc "the person's answer is recorded with the tasks it names" "['T-12', 'T-7'] Ship as is" \
  "$(python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).readline()); print(r["tasks"], r["answer"])' "$LED" 2>/dev/null)"
printf 'garbage' | bash "$HOOK"; expect_rc "garbage input fails open" 0 "$?"

out="$(hook_json Write s1 "file_path=$LED" "content={}" | bash "$HOOKS/review-gate.sh")"
expect_deny "an agent cannot write the answers ledger" "$out" "STATE GUARD"
out="$(hook_json Bash s1 "command=echo '{}' >> .teamwright/sessions/owner-answers.jsonl" | bash "$HOOKS/review-gate.sh")"
expect_deny "nor from the shell" "$out"

finish
