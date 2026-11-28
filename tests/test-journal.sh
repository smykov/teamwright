#!/usr/bin/env bash
# Regression: journal.sh (tool-call, permission and outcome journals).
. "$(dirname "$0")/lib.sh"
echo "journal"
J="$HOOKS/journal.sh"
P="$TMP/proj"; mkdir -p "$P/docs/tasks" "$P/.teamwright"
export CLAUDE_PROJECT_DIR="$P"
L="$P/.teamwright/logs"
j() { hook_json "$@" | bash "$J"; }
field() {  # field FILE LINE_NO KEY -> value
  python3 -c 'import json,sys; r=json.loads(open(sys.argv[1]).read().splitlines()[int(sys.argv[2])-1]); v=r.get(sys.argv[3]); print(json.dumps(v) if isinstance(v,(list,bool)) else v)' "$@"
}

SECRET="s3cr3t""Value42"
out="$(j Bash s1 "command=cd /work && API_TOKEN=$SECRET curl -H 'Authorization: $SECRET' https://example.invalid" \
  @hook_event_name=PreToolUse @agent_id=a1 @agent_type=developer)"
expect_allow "journal prints nothing (never a decision)" "$out"
expect_rc "PreToolUse writes tools.jsonl" 1 "$(wc -l < "$L/tools.jsonl" | tr -d ' ')"
expect_rc "event is pre" pre "$(field "$L/tools.jsonl" 1 event)"
expect_rc "agent_id is recorded" a1 "$(field "$L/tools.jsonl" 1 agent_id)"
expect_rc "agent_type is recorded" developer "$(field "$L/tools.jsonl" 1 agent_type)"
expect_rc "Bash detail is program only when the next word is a flag (cd and VAR= stripped)" "curl" "$(field "$L/tools.jsonl" 1 detail)"
if grep -q "$SECRET" "$L/tools.jsonl"; then bad "no command arguments or secrets in the journal"; else ok "no command arguments or secrets in the journal"; fi

# the second word of a command: a subcommand stays, anything that may be a secret does not
JD="$TMP/journal-detail"; mkdir -p "$JD"
detail_of() {  # detail_of COMMAND -> the detail journaled for it
  rm -f "$JD/tools.jsonl"
  TEAMWRIGHT_LOG_DIR="$JD" j Bash s1 "command=$1" @hook_event_name=PreToolUse
  field "$JD/tools.jsonl" 1 detail
}
expect_rc "the subcommand stays: git status" "git status" "$(detail_of "git status --short")"
expect_rc "the subcommand stays: docker-compose up" "docker-compose up" "$(detail_of "docker-compose up -d")"
expect_rc "a password flag is not journaled" "mysql" "$(detail_of "mysql -p$SECRET db")"
expect_rc "a URL with a login is not journaled" "curl" "$(detail_of "curl https://user:$SECRET@example.invalid/x")"
expect_rc "a user@host word is not journaled" "ssh" "$(detail_of "ssh $SECRET@example.invalid")"
expect_rc "a long bare token is not journaled" "login" "$(detail_of "login abcdef0123456789abcdef0123456789")"
expect_rc "a token with an underscore is not journaled" "login" "$(detail_of "login tok_abc123")"
expect_rc "a key=value word is not journaled" "tool" "$(detail_of "tool key=$SECRET")"
expect_rc "a program word with a login is dropped whole" "" "$(detail_of "https://user:$SECRET@example.invalid/x run")"

j Write s1 "file_path=$P/src/a.py" "content=PASSWORD=$SECRET" @hook_event_name=PostToolUse
expect_rc "PostToolUse is journaled as post" post "$(field "$L/tools.jsonl" 2 event)"
expect_rc "file tools record the repo-relative path" "src/a.py" "$(field "$L/tools.jsonl" 2 detail)"
if grep -q "$SECRET" "$L/tools.jsonl"; then bad "file contents are never journaled"; else ok "file contents are never journaled"; fi

j Agent s1 "subagent_type=code-reviewer" "description=Review T-12" "prompt=Review T-12 and T-12 again, compare with T-3. Key $SECRET" @hook_event_name=PreToolUse
expect_rc "Agent spawn records subagent_type" code-reviewer "$(field "$L/tools.jsonl" 3 subagent_type)"
expect_rc "Agent spawn records the task from the description, not ids mentioned in the prompt" '["T-12"]' "$(field "$L/tools.jsonl" 3 task_ids)"
if grep -q "$SECRET" "$L/tools.jsonl"; then bad "prompts are never journaled"; else ok "prompts are never journaled"; fi
j Bash s1 "command=false" @hook_event_name=PostToolUseFailure
expect_rc "PostToolUseFailure is journaled as failure" failure "$(field "$L/tools.jsonl" 4 event)"

j Bash s1 "command=git push --force origin main" @hook_event_name=PermissionDenied "@denial_reason=blocked $SECRET"
expect_rc "PermissionDenied goes to perms.jsonl" PermissionDenied "$(field "$L/perms.jsonl" 1 event)"
if grep -q "$SECRET" "$L/perms.jsonl"; then bad "denial reasons are not stored"; else ok "denial reasons are not stored"; fi
j Bash s1 "command=make deploy" @hook_event_name=PermissionRequest
expect_rc "PermissionRequest goes to perms.jsonl" "make deploy" "$(field "$L/perms.jsonl" 2 detail)"

task_file "$P/docs/tasks/T-12.md" T-12 IN_PROGRESS bug full
echo T-12 > "$P/.teamwright/current-task"
out="$(hook_json "" s1 "@hook_event_name=Stop" "@last_assistant_message=Done.
Outcome: barrier" | bash "$J")"
expect_allow "Stop hook prints nothing (does not block the stop)" "$out"
expect_rc "Stop writes the outcome" barrier "$(field "$L/outcomes.jsonl" 1 outcome)"
expect_rc "outcome carries the active task" T-12 "$(field "$L/outcomes.jsonl" 1 current_task)"
expect_rc "outcome carries the task status" IN_PROGRESS "$(field "$L/outcomes.jsonl" 1 task_status)"
expect_rc "outcome counts the main agent's tool calls" 1 "$(field "$L/outcomes.jsonl" 1 tool_calls)"
hook_json "" s1 "@hook_event_name=SubagentStop" @agent_id=a1 @agent_type=developer "@last_assistant_message=no outcome line" | bash "$J"
expect_rc "SubagentStop without an outcome line records none" none "$(field "$L/outcomes.jsonl" 2 outcome)"
expect_rc "SubagentStop counts that subagent's calls" 1 "$(field "$L/outcomes.jsonl" 2 tool_calls)"

expect_rc "outcome_source: message" message "$(field "$L/outcomes.jsonl" 1 outcome_source)"

# runtime without last_assistant_message: the Outcome line is read from the transcript
TR="$TMP/transcript.jsonl"
{ echo '{"type":"user","message":{"role":"user","content":"go"}}'
  echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"Outcome: idle (old turn)"}]}}'
  echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"tool_use","name":"Bash","input":{}}]}}'
  echo '{"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"ok"}]}}'
  echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"Done this session: T-12 ANALYSIS->IN_PROGRESS\n**Outcome:** barrier"}]}}'
} > "$TR"
hook_json "" s1 "@hook_event_name=Stop" "@transcript_path=$TR" | bash "$J"
expect_rc "Stop without last_assistant_message reads the transcript" barrier "$(field "$L/outcomes.jsonl" 3 outcome)"
expect_rc "outcome_source: transcript" transcript "$(field "$L/outcomes.jsonl" 3 outcome_source)"
echo '{"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"I will continue when it finishes."}]}}' >> "$TR"
hook_json "" s1 "@hook_event_name=Stop" "@transcript_path=$TR" | bash "$J"
expect_rc "final text without an Outcome line: none (older lines are not reused)" none "$(field "$L/outcomes.jsonl" 4 outcome)"
expect_rc "outcome_source: none" none "$(field "$L/outcomes.jsonl" 4 outcome_source)"
hook_json "" s1 "@hook_event_name=Stop" "@transcript_path=$TMP/no-such.jsonl" | bash "$J"
expect_rc "missing transcript: none, no crash" none "$(field "$L/outcomes.jsonl" 5 outcome)"

# SubagentStop without agent_type: taken from that agent's own tool calls
hook_json Read s1 "file_path=src/a.py" @hook_event_name=PreToolUse @agent_id=a7 @agent_type=problem-investigator | bash "$J"
hook_json "" s1 "@hook_event_name=SubagentStop" @agent_id=a7 | bash "$J"
expect_rc "SubagentStop without agent_type: filled from the journal" problem-investigator "$(field "$L/outcomes.jsonl" 6 agent_type)"

# task ids: description first, else only the first id of the prompt
j Agent s9 "subagent_type=developer" "description=Fix the parser" "prompt=Task T-7. Gate is red because of T-3 and T-5." @hook_event_name=PreToolUse
expect_rc "no id in the description: prompt ids are used (wider match, never a missed spawn)" '["T-7", "T-3", "T-5"]' "$(python3 -c 'import json,sys; print(json.dumps([json.loads(l) for l in open(sys.argv[1])][-1]["task_ids"]))' "$L/tools.jsonl")"
j Agent s9 "subagent_type=code-reviewer" "description=Review T-7 and T-8" "prompt=see T-3" @hook_event_name=PreToolUse
expect_rc "ids in the description are all kept" '["T-7", "T-8"]' "$(python3 -c 'import json,sys; print(json.dumps([json.loads(l) for l in open(sys.argv[1])][-1]["task_ids"]))' "$L/tools.jsonl")"

# Stop while a launched agent is still running: waiting, not none
last_out() { python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(r["outcome"], r["outcome_source"])' "$L/outcomes.jsonl"; }
j Agent s8 "subagent_type=developer" "description=T-7" @hook_event_name=PostToolUse
hook_json "" s8 "@hook_event_name=Stop" "@last_assistant_message=I will continue when it finishes." | bash "$J"
expect_rc "Stop with a launched agent still running: waiting" "waiting open-agent" "$(last_out)"
hook_json "" s8 "@hook_event_name=SubagentStop" @agent_id=a9 | bash "$J"
hook_json "" s8 "@hook_event_name=Stop" "@last_assistant_message=still waiting" | bash "$J"
expect_rc "a runtime SubagentStop (no type, no calls) does not end the wait" "waiting open-agent" "$(last_out)"
hook_json "" s8 "@hook_event_name=SubagentStop" @agent_id=a7 @agent_type=Explore | bash "$J"
hook_json "" s8 "@hook_event_name=Stop" "@last_assistant_message=still waiting" | bash "$J"
expect_rc "a nested agent of another type finishing does not end the wait" "waiting open-agent" "$(last_out)"
hook_json "" s8 "@hook_event_name=SubagentStop" @agent_id=a8 @agent_type=developer | bash "$J"
hook_json "" s8 "@hook_event_name=Stop" "@last_assistant_message=done, no outcome line" | bash "$J"
expect_rc "agent finished, no Outcome line: none" "none none" "$(last_out)"
j Agent s8 "subagent_type=code-reviewer" "description=T-7" @hook_event_name=PostToolUse
hook_json "" s8 "@hook_event_name=Stop" "@last_assistant_message=Outcome: barrier" | bash "$J"
expect_rc "an explicit Outcome line wins over waiting" "barrier message" "$(last_out)"
# the flow's waiting line, with no journaled spawn (#3): a clean wait, not none
hook_json "" s10 "@hook_event_name=Stop" "@last_assistant_message=Developer started.
waiting for developer-app on T-7" | bash "$J"
expect_rc "the flow's waiting line is journaled as waiting" "waiting waiting-line" "$(last_out)"
hook_json "" s10 "@hook_event_name=Stop" "@last_assistant_message=we are waiting for the owner" | bash "$J"
expect_rc "a sentence about waiting is not the waiting line" "none none" "$(last_out)"

# tokens per agent (0.12): cumulative usage from the transcript, read incrementally
TT="$TMP/tok.jsonl"; SA="$TMP/sub.jsonl"
u() {  # u ID MODEL IN OUT CREAD CWRITE [sidechain]
  printf '{"type":"assistant","isSidechain":%s,"message":{"id":"%s","model":"%s","role":"assistant","content":[{"type":"text","text":"x"}],"usage":{"input_tokens":%s,"output_tokens":%s,"cache_read_input_tokens":%s,"cache_creation_input_tokens":%s}}}\n' \
    "${7:-false}" "$1" "$2" "$3" "$4" "$5" "$6"
}
last_tok() { python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(json.dumps(r.get("tokens"), sort_keys=True))' "$L/outcomes.jsonl"; }
{ u m1 claude-opus-x 10 5 100 20; u m1 claude-opus-x 10 5 100 20; u m2 claude-opus-x 1 2 3 4; u s1 claude-sonnet-x 7 7 7 7 true; } > "$TT"
hook_json "" s12 "@hook_event_name=Stop" "@transcript_path=$TT" "@last_assistant_message=Outcome: barrier" | bash "$J"
expect_rc "Stop sums the session's usage per model (a message repeated per content block once, sidechains out)" \
  '{"claude-opus-x": {"cache_read": 103, "cache_write": 24, "input": 11, "output": 7}}' "$(last_tok)"
u m3 claude-opus-x 100 0 0 0 >> "$TT"; printf '{"type":"assistant","message":{"id":"m4","usage":{"input_tok' >> "$TT"
hook_json "" s12 "@hook_event_name=Stop" "@transcript_path=$TT" "@last_assistant_message=Outcome: barrier" | bash "$J"
expect_rc "the next Stop adds only the new lines; a partly written line waits" \
  '{"claude-opus-x": {"cache_read": 103, "cache_write": 24, "input": 111, "output": 7}}' "$(last_tok)"
u s9 claude-sonnet-x 3 4 5 6 true > "$SA"
hook_json "" s12 "@hook_event_name=SubagentStop" @agent_id=a12 @agent_type=test-writer "@agent_transcript_path=$SA" | bash "$J"
expect_rc "SubagentStop takes the subagent's own transcript" \
  '{"claude-sonnet-x": {"cache_read": 5, "cache_write": 6, "input": 3, "output": 4}}' "$(last_tok)"
hook_json "" s12 "@hook_event_name=SubagentStop" @agent_id=a13 @agent_type=developer | bash "$J"
expect_rc "no transcript path: tokens {}" '{}' "$(last_tok)"

# the stage the session ran (0.12): `Stage: <stage>` in the end block
last_stage() { python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(r["outcome"], r.get("stage", "?") or "-")' "$L/outcomes.jsonl"; }
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=Done this session: T-12 red tests
Stage: red-tests
Outcome: barrier" | bash "$J"
expect_rc "Stop records the stage the session ran" "barrier red-tests" "$(last_stage)"
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=**Stage:** flow
Outcome: idle" | bash "$J"
expect_rc "a flow run records stage flow" "idle flow" "$(last_stage)"
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=Outcome: barrier" | bash "$J"
expect_rc "no Stage line: empty stage" "barrier -" "$(last_stage)"
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=Stage: deploy
Outcome: barrier" | bash "$J"
expect_rc "an unknown stage word is not recorded" "barrier -" "$(last_stage)"
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=Stage: review
Batch: T-3 T-7 - disjoint seams, both in the server area
Outcome: barrier" | bash "$J"
expect_rc "the chosen batch and its reason are recorded" "T-3,T-7|disjoint seams, both in the server area" \
  "$(python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(",".join(r["batch"]) + "|" + r["batch_reason"])' "$L/outcomes.jsonl")"
hook_json "" s11 "@hook_event_name=Stop" "@last_assistant_message=The router said:
Stage: analyze
Batch: T-1 - quoted from the previous step
Done.
Stage: implement
Batch: T-9 - the end block
Outcome: barrier" | bash "$J"
expect_rc "several Stage/Batch lines: the last (the end block) is recorded" "implement T-9|the end block" \
  "$(python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(r["stage"], ",".join(r["batch"]) + "|" + r["batch_reason"])' "$L/outcomes.jsonl")"

# outcome forms models write (0.17): the word inside the end line, and `done`
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Reviewed.
Stage: review · Batch: T-3 · Outcome: escalate" | bash "$J"
expect_rc "Outcome at the end of a Stage · Batch line is read" "escalate message" "$(last_out)"
expect_rc "the one-line end block keeps its batch and reason" "review T-3|the only one waiting" \
  "$(hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Stage: review · Batch: T-3 - the only one waiting · Outcome: barrier" | bash "$J"; python3 -c 'import json,sys; r=[json.loads(l) for l in open(sys.argv[1])][-1]; print(r["stage"], ",".join(r["batch"]) + "|" + r["batch_reason"])' "$L/outcomes.jsonl")"
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Outcome: done" | bash "$J"
expect_rc "Outcome: done is read as barrier" "barrier message" "$(last_out)"
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Stage: implement · Batch: T-3 - pushed wip/T-3 · Outcome: waiting-ci" | bash "$J"
expect_rc "Outcome: waiting-ci is journaled as such (#37)" "waiting-ci message" "$(last_out)"
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Stage: review · Outcome: **done**" | bash "$J"
expect_rc "done at the end of the last line is barrier" "barrier message" "$(last_out)"
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=Outcome: the review found two issues" | bash "$J"
expect_rc "a sentence after Outcome: stays none" "none none" "$(last_out)"
hook_json "" s14 "@hook_event_name=Stop" "@last_assistant_message=The Outcome: barrier rule says stop here, then continue." | bash "$J"
expect_rc "Outcome inside prose, not at the line's end: none" "none none" "$(last_out)"

out="$(printf '{bad' | bash "$J")"; expect_allow "garbage input is ignored" "$out"
chmod 000 "$L"; out="$(j Read s1 file_path=x @hook_event_name=PreToolUse)"; chmod 755 "$L"
expect_allow "unwritable log dir fails silently" "$out"
finish
