#!/usr/bin/env bash
# Regression: scripts/metrics/tw-metrics (behind /teamwright:metrics) on a synthetic repository,
# synthetic hook journals and synthetic Claude Code transcripts.
. "$(dirname "$0")/lib.sh"
echo "tw-metrics"
M="$KIT/template/scripts/metrics/tw-metrics"
R="$TMP/widget"
mkdir -p "$R" && cd "$R" || exit 1
git init -q -b main .

# c DATE-TIME MESSAGE [FILE...] - commit at a fixed time (UTC), touching FILEs.
c() {
  local d="$1" msg="$2" f
  shift 2
  for f in "$@"; do mkdir -p "$(dirname "$f")"; echo "$d $RANDOM" >> "$f"; git add "$f"; done
  GIT_AUTHOR_DATE="${d}Z" GIT_COMMITTER_DATE="${d}Z" git commit -q --allow-empty -m "$msg"
}
as_agent() { GIT_AUTHOR_NAME="Claude" GIT_AUTHOR_EMAIL="noreply@anthropic.com" "$@"; }
as_bot() { GIT_AUTHOR_NAME="dependabot[bot]" GIT_AUTHOR_EMAIL="bot@example.invalid" "$@"; }
TRAILER="Co-Authored-By: Claude Sonnet 4.5 <noreply@anthropic.com>"
py_tests() { mkdir -p tests; : > tests/test_core.py; local i; for i in $(seq 1 "$1"); do printf 'def test_case_%s():\n    assert True\n' "$i" >> tests/test_core.py; done; git add tests/test_core.py; }

# week of 2026-01-05: a person starts, two tests, a release tag
py_tests 2
c 2026-01-05T09:00:00 "feat: secret-subject-alpha" src/app.py
git tag v0.1.0
c 2026-01-06T09:00:00 "fix: secret-subject-beta" src/app.py
# week of 2026-01-12: agent instructions arrive, tasks run, an agent author and a bot
c 2026-01-12T08:00:00 "docs: agent map" CLAUDE.md
c 2026-01-12T09:00:00 "chore(task): T-1 TODO→IN_PROGRESS"
c 2026-01-12T11:00:00 "feat: T-1 parser

$TRAILER" src/parser.py
c 2026-01-12T12:00:00 "chore(task): T-1 IN_PROGRESS→NEEDS_REVIEW"
c 2026-01-12T13:00:00 "chore(task): T-1 NEEDS_REVIEW→IN_PROGRESS"
as_agent c 2026-01-12T15:00:00 "fix: T-1 review finding" src/parser.py
c 2026-01-12T16:00:00 "chore(task): T-1 IN_PROGRESS→NEEDS_REVIEW"
c 2026-01-12T17:00:00 "chore(task): T-1 NEEDS_REVIEW→CODE_COMPLETE"
c 2026-01-12T19:00:00 "chore(task): T-1 CODE_COMPLETE→DONE"
as_bot c 2026-01-13T09:00:00 "build(deps): bump a library" requirements.txt
c 2026-01-14T09:00:00 "chore(task): T-2 TODO→IN_PROGRESS"
py_tests 5
c 2026-01-14T10:00:00 "test: T-2 more cases

$TRAILER"
c 2026-01-14T12:00:00 "chore(task): T-2 IN_PROGRESS→NEEDS_REVIEW"
c 2026-01-14T13:00:00 "chore(task): T-2 NEEDS_REVIEW→CODE_COMPLETE"
c 2026-01-14T14:00:00 "chore(task): T-2 CODE_COMPLETE→DONE"
git tag v0.2.0
# week of 2026-01-19: go tests appear
mkdir -p pkg && printf 'package pkg\nfunc TestOne(t *testing.T) {}\nfunc TestTwo(t *testing.T) {}\nfunc helper() {}\n' > pkg/a_test.go && git add pkg/a_test.go
c 2026-01-19T09:00:00 'Revert "fix: secret-subject-beta"' src/app.py

# --- synthetic transcripts under a throwaway Claude config dir
ENC="$(printf '%s' "$R" | sed 's/[^A-Za-z0-9]/-/g')"
TD="$CLAUDE_CONFIG_DIR/projects/$ENC"
mkdir -p "$TD/s1/subagents" "$CLAUDE_CONFIG_DIR/projects/${ENC}-other"
cat > "$TD/s1.jsonl" <<EOF
{"type":"user","timestamp":"2026-01-12T09:00:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"role":"user","content":"secret-prompt-text"}}
{"type":"assistant","timestamp":"2026-01-12T09:01:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"id":"m1","model":"claude-test-model","usage":{"input_tokens":1000,"output_tokens":100,"cache_read_input_tokens":0,"cache_creation_input_tokens":0},"content":[{"type":"text","text":"x"}]}}
{"type":"assistant","timestamp":"2026-01-12T09:01:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"id":"m1","model":"claude-test-model","usage":{"input_tokens":1000,"output_tokens":100,"cache_read_input_tokens":0,"cache_creation_input_tokens":0},"content":[{"type":"tool_use","name":"Agent","input":{"subagent_type":"code-reviewer","prompt":"secret-prompt-text"}}]}}
{"type":"user","timestamp":"2026-01-12T09:05:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"role":"user","content":[{"type":"tool_result","is_error":true,"content":"boom"}]}}
{"type":"user","timestamp":"2026-01-12T09:10:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}
{"type":"assistant","timestamp":"2026-01-12T11:00:00Z","cwd":"$R","gitBranch":"task/T-1","message":{"id":"m2","model":"claude-test-model","usage":{"input_tokens":0,"output_tokens":0,"cache_read_input_tokens":2000000,"cache_creation_input_tokens":0},"content":[{"type":"tool_use","name":"Bash","input":{}}]}}
EOF
cat > "$TD/s1/subagents/agent-a.jsonl" <<EOF
{"type":"assistant","timestamp":"2026-01-14T10:00:00Z","cwd":"$R","gitBranch":"task/T-2","isSidechain":true,"message":{"id":"m3","model":"claude-other-model","usage":{"input_tokens":500,"output_tokens":0},"content":[]}}
EOF
# a sibling project whose encoded name starts the same: not this repository
cat > "$CLAUDE_CONFIG_DIR/projects/${ENC}-other/x.jsonl" <<EOF
{"type":"assistant","timestamp":"2026-01-12T09:01:00Z","cwd":"${R}-other","message":{"id":"m9","model":"claude-test-model","usage":{"input_tokens":999999,"output_tokens":0},"content":[]}}
EOF
mkdir -p .teamwright
cat > .teamwright/tw-metrics.json <<'EOF'
{"window_days": 7,
 "prices": {"as_of": "2099-01-01", "models": {"test-model": {"input": 10, "output": 100, "cache_read": 1, "cache_write": 0}}}}
EOF
# hook journal: one escalation
L="$R/.teamwright/logs"; mkdir -p "$L"
printf '{"ts":"2026-01-14T11:00:00Z","event":"Stop","session_id":"j1","outcome":"escalate","batch":["T-2"]}\n' > "$L/outcomes.jsonl"

J="$TMP/out.json"
python3 "$M" --format json > "$J" 2>"$TMP/err"; expect_rc "json run exits 0" 0 "$?"
q() { python3 -c "import json,sys; d=json.load(open('$J')); print($1)"; }
expect_rc "schema version" 1 "$(q "d['schema_version']")"
expect_rc "sources: git, hooks, transcripts; no CI" "True True True False" "$(q "' '.join(str(d['sources'][k]) for k in ('git','hooks','transcripts','ci'))")"
expect_rc "ledger commits are not work commits" "8 10" "$(q "'%d %d' % (d['summary']['work_commits'], d['summary']['ledger_commits'])")"
expect_rc "authors as classes: human / agent / bot" "6 1 1" "$(q "'%(human)d %(agent)d %(bot)d' % d['summary']['authors']")"
expect_rc "agent share: trailer or agent author" "3/8" "$(q "'%d/%d' % (d['summary']['agent_share']['num'], d['summary']['agent_share']['n'])")"
expect_rc "fix share over work commits, reverts apart" "2/8 1" "$(q "'%d/%d %d' % (d['summary']['fix_share']['num'], d['summary']['fix_share']['n'], d['summary']['reverts'])")"
expect_rc "tasks done" 2 "$(q "d['summary']['tasks_done']")"
expect_rc "cycle time in hours: median, p75, n" "7.5 8.75 2" "$(q "'%s %s %s' % (d['summary']['cycle_h']['median'], d['summary']['cycle_h']['p75'], d['summary']['cycle_h']['n'])")"
expect_rc "review rounds per reviewed task" 1.5 "$(q "d['summary']['review_rounds']['mean']")"
expect_rc "rework rate: one of two sent back" "1/2" "$(q "'%d/%d' % (d['summary']['rework_rate']['num'], d['summary']['rework_rate']['n'])")"
expect_rc "time in status: IN_PROGRESS of T-1 counts both stretches" 6.0 "$(q "[t for t in d['tasks'] if t['cycle_h'] == 10.0][0]['status_h']['IN_PROGRESS']")"
expect_rc "weekly rows, Monday keys" "2026-01-05 2026-01-12 2026-01-19" "$(q "' '.join(w['week'] for w in d['weekly'])")"
expect_rc "tests per weekly snapshot (python, then go)" "2 5 7" "$(q "' '.join(str(w['tests']) for w in d['weekly'])")"
expect_rc "tests by pattern" "{'python': 5, 'go': 2}" "$(q "d['summary']['tests_by_pattern']")"
expect_rc "release lead time from the second tag" 6 "$(q "d['summary']['release_lead_days']['n']")"
# tokens: m1 once (streamed twice), m2, m3; the sibling project is not read
expect_rc "tokens deduplicated by message id, sibling project left out" 2001600 "$(q "d['summary']['tokens']")"
expect_rc "cost at the configured price; unpriced model left out" 2.02 "$(q "d['summary']['cost_usd_est']")"
expect_rc "the unpriced model is named" true "$(q "any(w['code']=='unpriced' and 'claude-other-model' in w['message'] for w in d['warnings'])" | tr A-Z a-z)"
expect_rc "cost is marked notional" true "$(q "any(w['code']=='cost-notional' for w in d['warnings'])" | tr A-Z a-z)"
expect_rc "tokens per task by branch" 2001100 "$(q "[t for t in d['tasks'] if t['cycle_h'] == 10.0][0]['tokens']")"
expect_rc "roles from transcripts; check roles share" "{'code-reviewer': 1} 1.0" "$(q "'%s %s' % (d['summary']['roles'], d['summary']['check_role_share']['value'])")"
expect_rc "interrupts, escalations (journal), tool errors per 100" "1 1 50.0" "$(q "'%s %s %s' % (d['summary']['interrupts'], d['summary']['escalations'], d['summary']['tool_errors_per_100'])")"
expect_rc "active time: gaps up to 15 minutes" 0.17 "$(q "d['summary']['active_h']")"
expect_rc "auto event: first agent instructions" "agent-instructions 2026-01-12 auto" "$(q "' '.join([(e['name'], e['date'], e['source']) for e in d['events'] if e['name']=='agent-instructions'][0])")"
expect_rc "event window: before and after" "2 5" "$(q "'%d %d' % ([e for e in d['events'] if e['name']=='agent-instructions'][0]['before']['work_commits_per_week'], [e for e in d['events'] if e['name']=='agent-instructions'][0]['after']['work_commits_per_week'])")"
expect_rc "correlation, not causation" true "$(q "any(w['code']=='correlation' for w in d['warnings'])" | tr A-Z a-z)"

# privacy: ids hashed, no subjects, prompts, names or e-mails
for s in T-1 T-2 secret-subject secret-prompt anthropic.com dependabot example.invalid "$R"; do
  if grep -qF -- "$s" "$J"; then bad "output carries no '$s'"; else ok "output carries no '$s'"; fi
done
python3 "$M" --format json --raw-ids | grep -q '"T-1"'; expect_rc "--raw-ids prints ids as they are" 0 "$?"

# Markdown: tables, limitations, period filter
MD="$(python3 "$M" --since 2026-01-12 --until 2026-01-18 2>/dev/null)"
printf '%s' "$MD" | grep -q '^| Weeks | 1 |'; expect_rc "--since/--until narrow the weeks" 0 "$?"
printf '%s' "$MD" | grep -q 'Correlation, not causation'; expect_rc "events section warns" 0 "$?"
printf '%s' "$MD" | grep -q '^## Limitations'; expect_rc "limitations from warnings" 0 "$?"
printf '%s' "$MD" | grep -q 'subscription: notional'; expect_rc "cost row says notional" 0 "$?"

# manual events, --no-auto-events
python3 "$M" --format json --no-auto-events --event gates-on=2026-01-14 > "$J"
expect_rc "only the manual event" "gates-on manual" "$(q "' '.join(e['name'] + ' ' + e['source'] for e in d['events'])")"
python3 "$M" --event broken 2>/dev/null >/dev/null; expect_rc "a malformed --event is an error" 2 "$?"

# no transcripts, no journal: no data, not 0
mv .teamwright/logs "$TMP/logs.off"
python3 "$M" --format json --no-transcripts > "$J"
expect_rc "without transcripts and journal: tokens are no data" None "$(q "d['summary']['tokens']")"
expect_rc "weekly tokens are no data too" "None None None" "$(q "' '.join(str(w['tokens']) for w in d['weekly'])")"
expect_rc "the missing sources are warned" "True True" "$(q "' '.join(str(any(w['code']==c for w in d['warnings'])) for c in ('no-transcripts','no-journal'))")"
mv "$TMP/logs.off" .teamwright/logs

# trailer switched off in settings -> warning
mkdir -p .claude && printf '{"includeCoAuthoredBy": false}\n' > .claude/settings.json
python3 "$M" --format json > "$J"
expect_rc "trailer switched off in settings is warned" true "$(q "any(w['code']=='trailer-off' and 'project' in w['message'] for w in d['warnings'])" | tr A-Z a-z)"
rm -rf .claude

# --write: one file under docs/metrics, nothing else touched
before="$(git status --porcelain | sort)"
python3 "$M" --write >/dev/null 2>&1
ls docs/metrics/metrics-*.md >/dev/null 2>&1; expect_rc "--write saves docs/metrics/metrics-<date>.md" 0 "$?"
expect_rc "--write adds only docs/metrics" "?? docs/" "$(git status --porcelain | sort | grep -vxF -- "$before" | tr '\n' ' ' | sed 's/ $//')"
python3 "$M" --write --out-dir ../outside >/dev/null 2>&1; expect_rc "--out-dir outside the repository is refused" 2 "$?"
rm -rf docs/metrics

# --ci: skipped with a warning when gh cannot be used; failed share when it can
mkdir -p "$TMP/bin"
printf '#!/usr/bin/env bash\n[ "$1" = auth ] && exit 1\nexit 0\n' > "$TMP/bin/gh-noauth"
cat > "$TMP/bin/gh-ok" <<'SH'
#!/usr/bin/env bash
[ "$1" = auth ] && exit 0
echo '[{"conclusion":"failure","createdAt":"2026-01-12T10:00:00Z","updatedAt":"2026-01-12T10:05:00Z","status":"completed"},{"conclusion":"success","createdAt":"2026-01-13T10:00:00Z","updatedAt":"2026-01-13T10:03:00Z","status":"completed"}]'
SH
chmod +x "$TMP/bin/gh-noauth" "$TMP/bin/gh-ok"
TW_GH="$TMP/bin/gh-noauth" python3 "$M" --format json --ci > "$J"
expect_rc "--ci without auth: skipped with a warning" "False True" "$(q "'%s %s' % (d['sources']['ci'], any(w['code']=='ci-skipped' for w in d['warnings']))")"
TW_GH="$TMP/bin/gh-ok" python3 "$M" --format json --ci > "$J"
expect_rc "--ci: failed share of the week" "1/2" "$(q "'%d/%d' % (d['weekly'][1]['ci_failed_share']['num'], d['weekly'][1]['ci_failed_share']['n'])")"
python3 "$M" --format json > "$J"
expect_rc "no --ci: gh is never asked" False "$(q "d['sources']['ci']")"

# a checkout reached through a symlink (macOS: /var -> /private/var): Claude Code names the
# transcript directory after the logical path, not the resolved one
ln -s "$R" "$TMP/alias"
LTD="$CLAUDE_CONFIG_DIR/projects/$(printf '%s' "$TMP/alias" | sed 's/[^A-Za-z0-9]/-/g')"
mv "$TD" "$LTD"
(cd "$TMP/alias" && python3 "$M" --format json) > "$J"
expect_rc "symlinked checkout: transcripts found under the logical path" True "$(q "d['sources']['transcripts']")"
mv "$LTD" "$TD"

# rework by source, batched ledger commits, escalations per session (#48, #49, #55)
B="$TMP/batched"; mkdir -p "$B" && cd "$B" || exit 1
git init -q -b main .
c 2026-02-02T09:00:00 "chore(task): T-5 TODO→IN_PROGRESS"
c 2026-02-02T10:00:00 "feat: T-5 thing" src/a.py
c 2026-02-02T11:00:00 "chore(task): T-5 IN_PROGRESS→NEEDS_REVIEW"
c 2026-02-02T12:00:00 "chore(task): T-5 NEEDS_REVIEW→CODE_COMPLETE"
c 2026-02-02T13:00:00 "chore(task): T-5 CODE_COMPLETE→IN_PROGRESS"
c 2026-02-02T14:00:00 "chore(task): T-5 IN_PROGRESS→NEEDS_REVIEW"
c 2026-02-02T15:00:00 "chore(task): T-5 NEEDS_REVIEW→CODE_COMPLETE"
c 2026-02-02T16:00:00 "chore(task): T-5 CODE_COMPLETE→DONE"
c 2026-02-03T09:00:00 "feat: T-6 thing" src/b.py
c 2026-02-03T09:00:10 "chore(task): T-6 TODO→IN_PROGRESS"
c 2026-02-03T09:00:20 "chore(task): T-6 IN_PROGRESS→NEEDS_REVIEW"
c 2026-02-03T09:00:30 "chore(task): T-6 NEEDS_REVIEW→CODE_COMPLETE"
c 2026-02-03T09:00:40 "chore(task): T-6 CODE_COMPLETE→DONE"
mkdir -p .teamwright/logs
printf '{"@kit": {"version": "0.12.0"}}\n' > .teamwright/installed.json; git add .teamwright/installed.json; c 2026-02-02T08:00:00 "chore: kit 0.12.0"
printf '{"@kit": {"version": "0.13.0"}}\n' > .teamwright/installed.json; git add .teamwright/installed.json; c 2026-02-03T08:00:00 "chore: kit 0.13.0"
mkdir -p docs/tasks/T-5.follow-ups
printf -- '- [ ] Medium: empty header path has no log line\n- [ ] T-5 v1 mutant 03-log-text survived\n' > docs/tasks/T-5.follow-ups/1.md
git add docs/tasks; c 2026-02-02T15:30:00 "docs(task): T-5 follow-ups"
printf -- '- [x] Medium: empty header path has no log line - closed: logged\n- [ ] T-5 v1 mutant 03-log-text survived -> T-9\n' > docs/tasks/T-5.follow-ups/1.md
git add docs/tasks; c 2026-02-03T12:00:00 "docs(task): T-5 follow-up closed"
printf -- '- [x] Medium: empty header path has no log line - closed: logged\n- [ ] T-5 v1 mutant 03-log-text survived -> T-9 [post-release]\n' > docs/tasks/T-5.follow-ups/1.md
git add docs/tasks; c 2026-02-03T12:30:00 "docs(task): T-5 follow-up waits for the release"
printf 'version: 1\nprocess:\n  verify:\n    acceptance_rounds: 1\n' > .teamwright/config.yml
git add .teamwright/config.yml; c 2026-02-03T13:00:00 "chore: one acceptance round"
{ for i in 1 2 3; do printf '{"ts":"2026-02-02T1%d:30:00Z","event":"Stop","session_id":"loop","outcome":"escalate","batch":["T-5"]}\n' "$i"; done
  for i in 1 2; do printf '{"ts":"2026-02-03T1%d:30:00Z","event":"Stop","outcome":"escalate"}\n' "$i"; done
} > .teamwright/logs/outcomes.jsonl
python3 "$M" --format json --no-transcripts > "$J" 2>"$TMP/err"; expect_rc "batched repo: json run exits 0" 0 "$?"
expect_rc "rework split: by acceptance, not by review" "1/2 0/2 1/2" "$(q "' '.join('%d/%d' % (d['summary'][k]['num'], d['summary'][k]['n']) for k in ('rework_rate','rework_review_rate','rework_acceptance_rate'))")"
expect_rc "batched task left out of cycle medians" "7.0 1 1" "$(q "'%s %s %s' % (d['summary']['cycle_h']['median'], d['summary']['cycle_h']['n'], d['summary']['batched'])")"
expect_rc "batched warned" True "$(q "any(w['code']=='batched' for w in d['warnings'])")"
expect_rc "escalations once per session and task; no session and no task apart" "1 2" "$(q "'%s %s' % (d['summary']['escalations'], d['summary']['escalations_unattributed'])")"
python3 "$M" --no-transcripts > "$TMP/md" 2>&1
has() { if grep -qF -- "$3" "$2"; then ok "$1"; else bad "$1" "'$3' not in $2"; fi; }
has "markdown: rework label names both sources" "$TMP/md" "sent back after review or acceptance"
has "markdown: rework returned by acceptance" "$TMP/md" "returned by acceptance or verify"
has "markdown: batched count beside the cycle time" "$TMP/md" "1 batched left out"
has "markdown: unattributed escalations shown apart" "$TMP/md" "+2 with no session or task"
expect_rc "follow-ups: opened, closed, open at the end, Medium+ open" "2 1 1 0" "$(q "' '.join(str(d['summary']['follow_ups'][k]) for k in ('opened','closed','open_end','open_medium_plus_end'))")"
expect_rc "marking a line [post-release] keeps it the same line, counted as marked" "1" "$(q "d['summary']['follow_ups']['open_post_release_end']")"
expect_rc "follow-ups by origin; a link appended later is the same line" "1 1 0" "$(q "' '.join(str(d['summary']['follow_ups']['by_origin'][k]) for k in ('mutant','review','other'))")"
expect_rc "follow-ups per done task" 1.0 "$(q "d['summary']['follow_ups']['per_done_task']")"
expect_rc "a change of acceptance_rounds is an event" True "$(q "any(e['name']=='acceptance-rule' for e in d['events'])")"
has "markdown: follow-ups in the summary" "$TMP/md" "Follow-ups opened / closed"
has "markdown: follow-ups in the weekly table" "$TMP/md" "Follow-ups +/−/open"
expect_rc "first-pass acceptance: approved in round 1, never sent back" "1/2" "$(q "'%d/%d' % (d['summary']['first_pass']['num'], d['summary']['first_pass']['n'])")"
expect_rc "kit versions a day apart: one event row" "kit-0.12.0–0.13.0" "$(q "' '.join(e['name'] for e in d['events'] if e['name'].startswith('kit-'))")"
expect_rc "merged events warned" True "$(q "any(w['code']=='events-merged' for w in d['warnings'])")"
expect_rc "no release tag: releases per week is no data" None "$(q "d['summary']['releases_per_week']")"
has "markdown: first-pass acceptance" "$TMP/md" "First-pass acceptance"
has "markdown: a median over one task is too few" "$TMP/md" "n=1, too few"
has "markdown: release lead time says why it is no data" "$TMP/md" "fewer than 2 tags match release_tag_regex"
has "markdown: releases per week says why it is no data" "$TMP/md" "no tag matches release_tag_regex"
cd "$R" || exit 1
python3 "$M" --format json > "$J"
expect_rc "no follow-up files: follow-ups are no data" None "$(q "d['summary']['follow_ups']")"
expect_rc "releases per week from tags" 0.67 "$(q "d['summary']['releases_per_week']")"
expect_rc "token coverage of done tasks" "2/2" "$(q "'%d/%d' % (d['summary']['task_token_coverage']['num'], d['summary']['task_token_coverage']['n'])")"
python3 "$M" > "$TMP/md" 2>&1
has "markdown: cost per task names its coverage" "$TMP/md" "2 of 2 done tasks have token data"
printf '{"min_sample": 2}\n' > .teamwright/tw-metrics.json
python3 "$M" > "$TMP/md" 2>&1
has "min_sample lowers the threshold" "$TMP/md" "(n=2)"

# cost per task without a task branch (#47): the journal says which task a session was on
Z="$TMP/costs"; mkdir -p "$Z/.teamwright/logs" "$TMP/ci-logs" && cd "$Z" || exit 1
git init -q -b main .
for n in 1 2 3 4 5; do
  c "2026-03-0${n}T09:00:00" "chore(task): T-$n TODO→IN_PROGRESS"
  c "2026-03-0${n}T12:00:00" "chore(task): T-$n CODE_COMPLETE→DONE"
done
ZT="$TMP/costs-transcripts"; mkdir -p "$ZT"
msg() {  # msg SESSION TIME ID TOKENS
  printf '{"type":"assistant","timestamp":"%s","sessionId":"%s","gitBranch":"main","message":{"id":"%s","model":"claude-test-model","usage":{"input_tokens":%s,"output_tokens":0},"content":[]}}\n' \
    "$2" "$1" "$3" "$4" >> "$ZT/$1.jsonl"
}
spawn() {  # spawn FILE SESSION TIME ID
  printf '{"ts":"%s","event":"pre","session_id":"%s","tool":"Agent","subagent_type":"developer","task_ids":["%s"]}\n' "$3" "$2" "$4" >> "$1"
}
ZL=.teamwright/logs/tools.jsonl
# one session on main: before any role, then T-2, then T-3
msg flow 2026-03-02T08:00:00Z z0 7
spawn "$ZL" flow 2026-03-02T09:00:00Z T-2; msg flow 2026-03-02T09:10:00Z z1 100
spawn "$ZL" flow 2026-03-03T09:00:00Z T-3; msg flow 2026-03-03T09:10:00Z z2 1000
# the same session's Stop carries the same tokens: not counted again
printf '{"ts":"2026-03-03T10:00:00Z","event":"Stop","session_id":"flow","batch":["T-2","T-3"],"tokens":{"claude-test-model":{"input":1107}}}\n' > .teamwright/logs/outcomes.jsonl
# a runner's journal: a stage session on T-4, and a two-task session with a role on T-5
spawn "$TMP/ci-logs/tools.jsonl" ci1 2026-03-04T09:00:00Z T-4
spawn "$TMP/ci-logs/tools.jsonl" ci2 2026-03-05T08:00:00Z T-4
spawn "$TMP/ci-logs/tools.jsonl" ci2 2026-03-05T09:00:00Z T-5
{ printf '{"ts":"2026-03-04T10:00:00Z","event":"Stop","session_id":"ci1","batch":["T-4"],"tokens":{"claude-test-model":{"input":20000}}}\n'
  printf '{"ts":"2026-03-05T09:30:00Z","event":"SubagentStop","session_id":"ci2","agent_id":"a5","tokens":{"claude-test-model":{"input":300000}}}\n'
  printf '{"ts":"2026-03-05T10:00:00Z","event":"Stop","session_id":"ci2","batch":["T-4","T-5"],"tokens":{"claude-test-model":{"input":5}}}\n'
} > "$TMP/ci-logs/outcomes.jsonl"
per_task() { q "' '.join('%s=%s' % (t['id'], t['tokens']) for t in d['tasks'])"; }

python3 "$M" --format json --raw-ids --transcripts "$ZT" > "$J" 2>"$TMP/err"; expect_rc "costs: json run exits 0" 0 "$?"
expect_rc "a session on main: tokens go to the task its last role was started for" \
  "T-1=None T-2=100 T-3=1000 T-4=None T-5=None" "$(per_task)"
expect_rc "a session in both sources is counted once, tokens before any role stay in the total" 1107 "$(q "d['summary']['tokens']")"
expect_rc "done tasks without tokens: why" "1 0 2" \
  "$(q "' '.join(str(d['summary']['task_token_missing'][k]) for k in ('before_data','shared_session','no_session'))")"
expect_rc "low coverage is warned" True "$(q "any(w['code']=='token-coverage' for w in d['warnings'])")"
python3 "$M" --transcripts "$ZT" > "$TMP/md" 2>&1
has "markdown: the reasons stand next to the number" "$TMP/md" "1 done before the first session read, 2 named by no session read"

python3 "$M" --format json --raw-ids --transcripts "$ZT" --logs .teamwright/logs --logs "$TMP/ci-logs" > "$J" 2>"$TMP/err"
expect_rc "a runner's journal adds its sessions to the local transcripts" \
  "T-1=None T-2=100 T-3=1000 T-4=20000 T-5=300000" "$(per_task)"
expect_rc "the total has every session once" 321112 "$(q "d['summary']['tokens']")"
expect_rc "covered well enough: no warning" False "$(q "any(w['code']=='token-coverage' for w in d['warnings'])")"

# a session over two tasks with no role started: shared, not guessed
printf '{"ts":"2026-03-04T10:00:00Z","event":"Stop","session_id":"both","batch":["T-4","T-5"],"tokens":{"claude-test-model":{"input":9}}}\n' > "$TMP/both.jsonl"
python3 "$M" --format json --raw-ids --transcripts "$ZT" --logs "$TMP/both.jsonl" > "$J" 2>"$TMP/err"
expect_rc "a session over several tasks gives none of them its tokens" "None None 2" \
  "$(q "' '.join([str(t['tokens']) for t in d['tasks'] if t['id'] in ('T-4','T-5')] + [str(d['summary']['task_token_missing']['shared_session'])])")"
cd "$R" || exit 1

# security checks (#57): from the journal's `sec` lines
Q="$TMP/secm"; mkdir -p "$Q/.teamwright/logs" "$Q/web" && cd "$Q" || exit 1
git init -q -b main .
c 2026-04-01T08:00:00 "chore: init" web/readme.md
for n in 1 2 3; do c "2026-04-0${n}T09:00:00" "chore(task): T-$n TODO→IN_PROGRESS"; c "2026-04-0${n}T20:00:00" "chore(task): T-$n CODE_COMPLETE→DONE"; done
printf '{"dependencies": {"x": "1"}}\n' > web/package.json; git add web; c 2026-04-02T10:00:00 "feat(web): T-2 x"
python3 "$M" --format json > "$J" 2>/dev/null
expect_rc "tw-sec never ran: security is no data" None "$(q "d['security']")"
secl() {  # secl TIME TASK NEW BLOCKING SAST-STATE
  printf '{"ts":"%s","event":"sec","task":"%s","exit":0,"sca":{"state":"osv-scanner","new":%s,"blocking":%s},"sast":{"state":"%s","new":[],"blocking":[]}}\n' "$@" >> .teamwright/logs/sec.jsonl
}
secl 2026-04-01T10:00:00Z T-1 '[]' '[]' off
secl 2026-04-02T10:00:00Z T-2 '["a","b"]' '["a"]' missing
secl 2026-04-02T11:00:00Z T-2 '["a","b"]' '["a"]' missing
secl 2026-04-02T13:00:00Z T-2 '["b"]' '[]' missing
printf 'exceptions:\n  - id: R-1\n    reason: no fix yet\n    expires: 2999-01-01\n  - id: R-2\n    reason: old\n    expires: 2020-01-01\n' > .teamwright/sec-exceptions.yml
git add .teamwright/sec-exceptions.yml; c 2026-04-02T14:00:00 "chore: exceptions"
python3 "$M" --format json > "$J" 2>"$TMP/err"; expect_rc "security: json run exits 0" 0 "$?"
expect_rc "done tasks with a run; findings counted once over the task's runs" "2/3 2 1.0 1/2" \
  "$(q "'%(num)d/%(n)d' % d['security']['tasks_checked'], d['security']['sca']['new_findings'], d['security']['sca']['per_task'], '%(num)d/%(n)d' % d['security']['sca']['tasks_stopped']" | tr -d "(),'")"
expect_rc "from the first run that blocked to the first one without the finding" "3.0 0" "$(q "d['security']['fix_h']['median'], d['security']['still_blocking_at_last_run']" | tr -d '(),')"
expect_rc "a tool switched off or missing is not a clean result" "0 None" "$(q "d['security']['sast']['tasks'], d['security']['sast']['per_task']" | tr -d '(),')"
expect_rc "tasks that changed a manifest; exceptions in force and expired" "1 1 1" \
  "$(q "d['security']['tasks_changing_dependencies'], d['security']['exceptions']['in_force'], d['security']['exceptions']['not_applied']" | tr -d '(),')"
python3 "$M" > "$TMP/md" 2>&1
has "markdown: a security section" "$TMP/md" "## Security checks (scripts/tw-sec)"
has "markdown: static analysis that never ran is no data" "$TMP/md" "no data (never ran)"
cd "$R" || exit 1

# incidents (#61)
I="$TMP/inc"; mkdir -p "$I/docs/tasks" && cd "$I" || exit 1
git init -q -b main .
c 2026-05-01T08:00:00 "chore: init" readme.txt
python3 "$M" --format json > "$J" 2>/dev/null
expect_rc "no incident record: no data" None "$(q "d['incidents']")"
incident() {  # incident ID STATUS DETECTED RESTORED SEVERITY FOLLOW-UP
  printf -- '---\nid: %s\ntype: incident\nstatus: %s\ndetected_at: "%s"\nrestored_at: "%s"\nseverity: %s\n---\n\n## Postmortem\n\n- **Follow-up**: %s\n' "$@" > "docs/tasks/$1.md"
}
incident T-1 DONE 2026-05-02T10:00Z 2026-05-02T12:00Z high "F-001, P-030"
incident T-2 DONE "2026-05-03 10:00" 2026-05-03T14:00Z low F-002
incident T-3 IN_PROGRESS 2026-05-03T10:00Z "" high "-"
incident T-4 DONE 2026-04-01T10:00Z 2026-04-01T11:00Z high F-003
git add docs; c 2026-05-03T20:00:00 "chore(task): incidents"
python3 "$M" --format json --since 2026-04-27 > "$J" 2>"$TMP/err"
expect_rc "incidents of the period: detected, not restored, median hours to restore, with a principle" "3 1 3.0 1/2" \
  "$(q "d['incidents']['detected'], d['incidents']['not_restored'], d['incidents']['restore_h']['median'], '%(num)d/%(n)d' % d['incidents']['with_principle']" | tr -d "(),'")"
python3 "$M" > "$TMP/md" 2>&1; has "markdown: an incidents section" "$TMP/md" "Time to restore, h"
cd "$R" || exit 1

# DORA keys (#59)
D4="$TMP/dora"; mkdir -p "$D4/docs/tasks" && cd "$D4" || exit 1
git init -q -b main .
c 2026-06-01T08:00:00 "chore: init" a.txt
python3 "$M" --format json > "$J" 2>/dev/null
expect_rc "no tag, no incident: every key is no data with a reason" "None None None None 4" \
  "$(q "*[d['dora'][k] for k in ('deploy_frequency','lead_time_days','change_failure_rate','time_to_restore_h')], len(d['dora']['why'])" | tr -d "(),")"
tag() { GIT_COMMITTER_DATE="$2Z" git tag -a "$1" -m "$1"; }
tag v0.1.0 2026-06-01T09:00:00
c 2026-06-08T08:00:00 "feat: T-1 one" b.txt; BAD="$(git rev-parse HEAD)"
tag v0.2.0 2026-06-08T20:00:00
c 2026-06-09T08:00:00 "Revert \"feat: T-1 one\"

This reverts commit $BAD." b.txt
c 2026-06-15T08:00:00 "feat: T-2 two" c.txt
tag v0.3.0 2026-06-15T20:00:00
c 2026-06-16T08:00:00 "feat: T-3 three" d.txt; DROPPED="$(git rev-parse HEAD)"
c 2026-06-16T09:00:00 "Revert \"feat: T-3 three\"

This reverts commit $DROPPED." d.txt
c 2026-06-22T08:00:00 "feat: T-4 four" e.txt
tag v0.4.0 2026-06-22T20:00:00
printf -- '---\nid: T-9\ntype: bug\nstatus: TODO\nescaped_from: T-2\n---\n' > docs/tasks/T-9.md; git add docs
c 2026-06-23T08:00:00 "chore(task): T-9 created"
incident T-10 DONE 2026-06-24T10:00Z 2026-06-24T13:00Z high F-001
sed -i.bak 's/^severity:/caused_by: T-4\nseverity:/' docs/tasks/T-10.md; rm -f docs/tasks/T-10.md.bak
incident T-11 DONE 2026-06-02T10:00Z 2026-06-02T11:00Z low F-001
sed -i.bak 's/^severity:/caused_by: "external: provider outage"\nseverity:/' docs/tasks/T-11.md; rm -f docs/tasks/T-11.md.bak
git add docs; c 2026-06-28T08:00:00 "chore(task): incidents"
python3 "$M" --format json > "$J" 2>"$TMP/err"; expect_rc "dora: json run exits 0" 0 "$?"
expect_rc "all four keys: 4 deploys, 2 failed, median hours to restore" "4 1.0 2/4 2.0" \
  "$(q "d['dora']['deploys'], d['dora']['deploy_frequency'], '%(num)d/%(n)d' % d['dora']['change_failure_rate'], d['dora']['time_to_restore_h']['median']" | tr -d "(),'")"
expect_rc "each source is listed; work reverted before its deploy, an outage elsewhere and a defect past the window do not count" "1 1 0 0 0" \
  "$(q "*[d['dora']['failed_by_source'][k] for k in ('incident','revert','hotfix','rollback_tag','escaped_defect')]")"
printf '{"failure_window_days": 14}\n' > .teamwright-dora.json
python3 "$M" --format json --config .teamwright-dora.json > "$J" 2>/dev/null
expect_rc "a wider window takes the defect in" "1 3/4" "$(q "d['dora']['failed_by_source']['escaped_defect'], '%(num)d/%(n)d' % d['dora']['change_failure_rate']" | tr -d "(),'")"
python3 "$M" --event gate=2026-06-15 > "$TMP/md" 2>&1
has "markdown: a DORA section" "$TMP/md" "Change failure rate (a failure within 7 days of the deploy) | 50.0% (2/4) - incident 1, revert 1"
has "markdown: the keys before and after an event" "$TMP/md" "| Event | Deploys/wk |"
git tag -d v0.1.0 v0.2.0 v0.3.0 v0.4.0 >/dev/null
printf '#!/usr/bin/env bash\n[ "$1" = auth ] && exit 0\ncase " $* " in *" --workflow deploy.yml "*) echo %s ;; *) echo "[]" ;; esac\n' \
  "'[{\"headSha\":\"$BAD\",\"updatedAt\":\"2026-06-08T20:00:00Z\"},{\"headSha\":\"$BAD\",\"updatedAt\":\"2026-06-08T21:00:00Z\"}]'" > "$TMP/bin/gh-deploy"
chmod +x "$TMP/bin/gh-deploy"; printf '{"deploy_workflow": "deploy.yml"}\n' > .teamwright-dora.json
TW_GH="$TMP/bin/gh-deploy" python3 "$M" --format json --ci --config .teamwright-dora.json > "$J" 2>/dev/null
expect_rc "without tags: successful runs of deploy_workflow, one per commit" "1 runs of deploy.yml" "$(q "d['dora']['deploys'], d['dora']['deploy_source']" | tr -d "(),'")"
cd "$R" || exit 1

# config errors are loud
printf '{"windw_days": 3}\n' > .teamwright/tw-metrics.json
python3 "$M" >/dev/null 2>&1; expect_rc "an unknown config key is an error" 2 "$?"

# model provider (llm:, #78): its prices join the table; a change of provider is an event
cd "$R" || exit 1
mkdir -p scripts/hooks; cp "$KIT/template/scripts/hooks/_config.py" scripts/hooks/
printf '{"window_days": 7, "prices": {"as_of": "2099-01-01", "models": {"test-model": {"input": 10, "output": 100, "cache_read": 1, "cache_write": 0}}}}\n' > .teamwright/tw-metrics.json
printf 'version: 1\nllm:\n  provider: claude\n' > .teamwright/config.yml
git add -A; GIT_AUTHOR_DATE=2026-01-15T10:00:00Z GIT_COMMITTER_DATE=2026-01-15T10:00:00Z git commit -qm "chore: llm claude"
printf 'version: 1\nllm:\n  provider: glm\n  providers:\n    glm:\n      models:\n        opus: claude-other-model\n      prices:\n        claude-other-model:\n          input: 2000\n          output: 0\n' > .teamwright/config.yml
git add -A; GIT_AUTHOR_DATE=2026-01-15T11:00:00Z GIT_COMMITTER_DATE=2026-01-15T11:00:00Z git commit -qm "chore: llm glm"
python3 "$M" --format json > "$J" 2>"$TMP/err"; expect_rc "llm: json run exits 0" 0 "$?"
expect_rc "a provider's price prices its model (no longer unpriced)" "False" "$(q "any(w['code']=='unpriced' for w in d['warnings'])")"
expect_rc "a change of llm.provider is an event" True "$(q "any(e['name']=='model-provider' for e in d['events'])")"
expect_rc "no profile set: no profile event" False "$(q "any(e['name'].startswith('profile-') for e in d['events'])")"
printf 'version: 1\nprocess:\n  profile: fast\n' > .teamwright/config.yml
git add -A; GIT_AUTHOR_DATE=2026-01-20T10:00:00Z GIT_COMMITTER_DATE=2026-01-20T10:00:00Z git commit -qm "chore(process): profile fast"
printf 'version: 1\nprocess:\n  profile: fast\n  review:\n    blocking: medium\n' > .teamwright/config.yml
git add -A; GIT_AUTHOR_DATE=2026-01-21T10:00:00Z GIT_COMMITTER_DATE=2026-01-21T10:00:00Z git commit -qm "chore(process): blocking"
python3 "$M" --format json > "$J" 2>"$TMP/err"
expect_rc "process.profile fast is an event, once" 1 "$(q "sum(e['name']=='profile-fast' for e in d['events'])")"

# first release (0.33): days to release/first, day 0, bookkeeping, gate per area, FR own/inherited, compare
F="$TMP/firstrel"; mkdir -p "$F" && cd "$F" || exit 1
git init -q -b main .
mkdir -p .teamwright docs/tasks
printf 'version: 1\nprocess:\n  profile: fast\n  release:\n    start: 2026-03-01\n' > .teamwright/config.yml
c 2026-03-01T09:00:00 "chore: start" .teamwright/config.yml
printf '# Day 0\n- [ ] name\n- [ ] key\n' > docs/day0.md; git add -A; c 2026-03-01T10:00:00 "docs(release): day 0"
printf '# Day 0\n- [x] name\n- [-] key n/a: none\n' > docs/day0.md; git add -A; c 2026-03-03T10:00:00 "docs(release): day 0 closed"
c 2026-03-04T09:00:00 "feat: work" src/a.py
c 2026-03-04T10:00:00 "chore(task): T-1 TODO→ANALYSIS" docs/tasks/T-1.md
c 2026-03-04T11:00:00 "docs(task): T-1 review" docs/tasks/T-1.reviews/1.md
mkdir -p docs/tasks/T-1.follow-ups; printf -- '- [ ] T-1 r1#1 Medium docs: x (a.md) [post-release]\n- [ ] T-1 r1#2 Low style: y (a.py)\n' > docs/tasks/T-1.follow-ups/r1.md
git add -A; c 2026-03-05T09:00:00 "docs(task): T-1 follow-ups"
printf '# R\n\n## 4. Functional requirements\n\n- FR-01 a\n- FR-02 b\n\nAfter release:\n- FR-03 c\n\nRetired:\n- FR-02 - decisions.md #1, see FR-01\n\n## 5. Non-functional\n\n- NFR-01 fast\n' > docs/requirements.md
printf '# Inherited\n- NFR-10 offline\n- NFR-11 a11y\n- FR-20 settings\n' > docs/requirements.inherited.md
git add -A; c 2026-03-06T09:00:00 "docs: requirements" src/b.py
git tag release/first
printf -- '- [x] T-1 r1#1 Medium docs: x (a.md) [post-release] — closed: done\n- [ ] T-1 r1#2 Low style: y (a.py)\n' > docs/tasks/T-1.follow-ups/r1.md
git add -A; c 2026-03-08T09:00:00 "docs(task): T-1 follow-up closed after the release"
mkdir -p .teamwright/logs/gate
for d in 100 200 300; do printf '{"area": "app", "duration_s": %d, "cached": false}\n' $d; done > .teamwright/logs/gate/runs.jsonl
printf '{"area": "app", "duration_s": 9999, "cached": true}\n{"area": "web", "duration_s": 50, "cached": false}\n' >> .teamwright/logs/gate/runs.jsonl
python3 "$M" --format json --no-transcripts > "$J" 2>"$TMP/err"; expect_rc "first release: json run exits 0" 0 "$?"
fr() { q "d['first_release']$1"; }
expect_rc "days from release.start to the tag release/first, calendar days" 5 "$(fr "['days_to_release']")"
expect_rc "day 0: start to the commit that closed the checklist" 2 "$(fr "['day0_days']")"
expect_rc "bookkeeping: commits touching only process records, of all; fast target 30 %" "7 9 0.3" \
  "$(q "' '.join(str(d['first_release']['bookkeeping_share'][k]) for k in ('num','n','target'))")"
expect_rc "gate per area: real runs only, median, slowest named" "200.0 3 app" \
  "$(q "'%s %s %s' % (d['first_release']['gate']['areas']['app']['median'], d['first_release']['gate']['areas']['app']['n'], d['first_release']['gate']['slowest']['area'])")"
expect_rc "FR own / after release / retired / NFR own / inherited FR, NFR" "1 1 1 1 1 2" \
  "$(q "' '.join(str(d['first_release']['requirements'][k]) for k in ('fr_own','fr_after_release','fr_retired','nfr_own','fr_inherited','nfr_inherited'))")"
expect_rc "follow-ups open when the release went out (closed later still counts)" 2 "$(fr "['follow_ups_open_at_release']")"
cp "$J" "$TMP/baseline.json"
python3 "$M" --no-transcripts --compare "$TMP/baseline.json" > "$TMP/md" 2>&1
has "markdown: first release section" "$TMP/md" "## First release"
has "markdown: compared with the baseline, labels only" "$TMP/md" "| Days to the first release | 5 | 5 |"
python3 "$M" --format json --no-transcripts --compare "$TMP/baseline.json" > "$J" 2>&1
expect_rc "compare rows carry numbers only" True "$(q "all(isinstance(r['baseline'], (int, float, type(None))) for r in d['compare'])")"
printf 'not json' > "$TMP/bad.json"
python3 "$M" --no-transcripts --compare "$TMP/bad.json" >/dev/null 2>&1; expect_rc "--compare with a file that is not a snapshot exits 2" 2 "$?"

# ---- --portfolio (#52): one row per repository, totals only over those that have the source ----
mkdir -p "$TMP/secret-shop" "$TMP/plain" "$TMP/notrepo"
( cd "$TMP/secret-shop" && git init -q -b main . && c 2026-03-02T08:00:00 "feat: start" a.py
  for i in 1 2 3 4 5; do
    c "2026-03-03T0$i:00:00" "chore(task): T-$i TODO→IN_PROGRESS"
    c "2026-03-03T1$i:00:00" "chore(task): T-$i IN_PROGRESS→NEEDS_REVIEW"
    c "2026-03-04T0$i:00:00" "chore(task): T-$i NEEDS_REVIEW→CODE_COMPLETE"
    c "2026-03-04T1$i:00:00" "chore(task): T-$i CODE_COMPLETE→DONE"
  done )
( cd "$TMP/plain" && git init -q -b main . && as_agent c 2026-03-02T08:00:00 "feat: x" a.py; c 2026-03-03T08:00:00 "feat: y" a.py )
cd "$R" || exit 1
P=("$R" "$TMP/secret-shop" "$TMP/plain")
python3 "$M" --repo "$TMP/notrepo" --portfolio "${P[@]}" --no-transcripts --format json > "$J" 2>"$TMP/err"
expect_rc "portfolio: exits 0, also outside a repository" 0 "$?"
pm() { q "(d['repositories'][$1]['metrics']['$2'] or {}).get('$3')"; }
pt() { q "(d['total']['$1'] or {}).get('$2')"; }
one() { python3 "$M" --repo "$1" --no-transcripts --format json 2>/dev/null | python3 -c "import json,sys; d=json.load(sys.stdin)['summary']; print($2)"; }
expect_rc "portfolio: rows named by directory" "widget secret-shop plain" "$(q "' '.join(r['name'] for r in d['repositories'])")"
expect_rc "portfolio: a row equals the repository's own snapshot" "$(one "$R" "d['tasks_done'], d['cycle_h']['median'], d['agent_share']['num']")" \
  "$(pm 0 tasks_done value) $(pm 0 cycle_h value) $(pm 0 agent_share num)"
expect_rc "portfolio: no task records is no data, not 0" None "$(pm 2 tasks_done value)"
expect_rc "portfolio: a total only over the repositories that have it" 2 "$(pt tasks_done repos)"
expect_rc "portfolio: total tasks" "$(( $(pm 0 tasks_done value) + 5 ))" "$(python3 -c "print(int($(pt tasks_done value)))")"
expect_rc "portfolio: a median over all tasks, not over medians" "$(( $(pm 0 cycle_h n) + $(pm 1 cycle_h n) ))" "$(pt cycle_h n)"
expect_rc "portfolio: a share adds its counts, without the unreliable ones" True \
  "$(q "(lambda ok: d['total']['agent_share']['n'] == sum(c['n'] for c in ok) and d['total']['agent_share']['repos'] == len(ok))([c for c in (r['metrics']['agent_share'] for r in d['repositories']) if not c['unreliable']])")"
python3 "$M" --portfolio "${P[@]}" "$TMP/notrepo" --no-transcripts --anonymize > "$TMP/md" 2>"$TMP/err"
expect_rc "portfolio: one unreadable repository does not stop the table" 0 "$?"
has "portfolio: the unreadable one is a row without numbers" "$TMP/md" "| Repository 4 | not read | no data |"
has "portfolio: a partial total says so" "$TMP/md" "[2 of 4]"
has "portfolio: different periods are named" "$TMP/md" "The periods differ"
python3 "$M" --portfolio "${P[@]}" "$TMP/notrepo" --no-transcripts --anonymize --format json >> "$TMP/md" 2>>"$TMP/err"
cat "$TMP/err" >> "$TMP/md"
grep -qE "secret-shop|widget|notrepo|$TMP" "$TMP/md" && bad "portfolio: --anonymize leaves no name or path" || ok "portfolio: --anonymize leaves no name or path"
python3 "$M" --portfolio "$TMP/notrepo" --no-transcripts >/dev/null 2>&1; expect_rc "portfolio: nothing could be read exits 1" 1 "$?"
python3 "$M" --portfolio "${P[@]}" --compare x.json >/dev/null 2>&1; expect_rc "portfolio: options of one repository are refused" 2 "$?"
printf '{"portfolio": ["../plain", "../secret-shop"]}' > "$TMP/pf.json"
python3 "$M" --config "$TMP/pf.json" --portfolio --no-transcripts --format json > "$J" 2>&1
expect_rc "portfolio: the list from the config, relative to this repository" "plain secret-shop" "$(q "' '.join(r['name'] for r in d['repositories'])")"

# shipped files
python3 -m json.tool "$KIT/template/scripts/metrics/tw-metrics.example.json" >/dev/null; expect_rc "example config is JSON" 0 "$?"
[ -x "$M" ] && ok "tw-metrics is executable" || bad "tw-metrics is executable"

finish
