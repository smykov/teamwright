#!/usr/bin/env bash
# Regression: scripts/tw-eval - the evals of an area that calls a model - and the review gate
# that asks for them when a prompt changed.
. "$(dirname "$0")/lib.sh"
echo "tw-eval"
has() { if grep -qF -- "$3" "$2"; then ok "$1"; else bad "$1" "'$3' not in $2"; fi; }
review_text() {  # review_text ID VERDICT [RCA] [REVIEWER]
  printf -- '---\ntask: %s\nround: 1\nreviewer: %s\nverdict: %s\n%s---\nfindings\n' \
    "$1" "${4:-code-reviewer}" "$2" "${3:+rca_task: $3
}"
}
P="$TMP/bot"; mkdir -p "$P/scripts" "$P/.teamwright" "$P/prompts" "$P/evals" "$P/docs/tasks"; cd "$P" || exit 1
cp -R "$HOOKS" scripts/hooks; cp "$KIT/template/scripts/tw-eval" "$KIT/template/scripts/tw-run" "$KIT/template/scripts/tw-gate" scripts/
git init -q -b main .
# The runner reads its verdicts from prompts/system.txt: "<case> <passes of 3 runs> <ms> <usd>".
cat > evals/run.py <<'EOF'
import json, os, sys
n, model = int(os.environ["TW_EVAL_RUN"]), os.environ.get("TW_EVAL_MODEL")
print("starting", model or "default")
for l in open("prompts/system.txt"):
    case, passes, ms, usd = l.split()
    if case == "EXIT":
        sys.exit(int(passes))
    if case == "FLICKER" and n > 1:
        continue
    d = {"case": case, "passed": n <= int(passes) and model != "bad", "latency_ms": int(ms)}
    if usd != "-":
        d["cost_usd"] = float(usd)
    print(json.dumps(d))
EOF
conf() { printf 'version: 1\nmode: %s\nareas:\n  - name: bot\n    eval_command: "python3 evals/run.py"\n    eval_paths: [prompts/**, evals]\n    eval_threshold: 0.75\n%s' "$1" "${2:-}" > .teamwright/config.yml; }
prompt() { printf '%s\n' "$@" > prompts/system.txt; }
ev() { env -u CLAUDECODE python3 scripts/tw-eval "$@" > "$TMP/out" 2>&1; }
agent() { CLAUDECODE=1 python3 scripts/tw-eval "$@" > "$TMP/out" 2>&1; }
res() { python3 -c "import json; d=json.load(open('docs/evals/bot.result.json')); print($1)"; }
conf enforce
prompt "a 3 100 0.01" "b 2 100 0.01" "c 3 100 0.01" "d 1 900 0.01"
git add -A; git commit -qm "chore: init"

# ---- the run -------------------------------------------------------------------------
ev --check bot; expect_rc "never evaluated: exit 3, not a pass" 3 "$?"
ev bot; expect_rc "3 of 4 cases pass: at the threshold" 0 "$?"
expect_rc "a case passes at 2 of 3 runs, not at 1 of 3" "0.75 0.6667 0.3333" "$(res "d['pass_rate'], d['cases']['b'], d['cases']['d']" | tr -d '(),')"
expect_rc "p95 and cost per case over every run" "900 0.01" "$(res "d['latency_p95_ms'], d['cost_per_case_usd']" | tr -d '(),')"
ev --check bot; expect_rc "the recorded result is judged without a run" 0 "$?"
prompt "a 3 100 0.01" "b 0 100 0.01" "c 3 100 0.01" "d 1 900 0.01"
ev --check bot; expect_rc "a prompt edited after the eval: stale, exit 3" 3 "$?"
ev bot; expect_rc "below the threshold: exit 1" 1 "$?"
has "the failed cases are named" "$TMP/out" "failed: b, d"

# ---- the baseline ----------------------------------------------------------------------
agent bot --accept; expect_rc "an agent cannot accept a failing result as the baseline" 1 "$?"
prompt "a 3 100 0.01" "b 3 100 0.01" "c 3 100 0.01" "d 3 100 0.01"
ev bot; agent bot --accept; expect_rc "an agent accepts a passing result" 0 "$?"
prompt "a 3 100 0.01" "b 3 100 0.01" "c 3 100 0.01" "d 0 100 0.01"
ev bot; expect_rc "above the threshold but below the baseline: a regression" 1 "$?"
has "the regression names the baseline" "$TMP/out" "fell from the baseline's 1.000"
conf enforce $'    eval_tolerance: 0.3\n'; ev --check bot; expect_rc "within the tolerance: passes" 0 "$?"
agent bot --accept; expect_rc "an agent cannot accept a worse baseline, tolerated or not" 1 "$?"
ev bot --accept; expect_rc "a person can" 0 "$?"
prompt "a 3 100 0.01" "b 3 100 0.01" "c 3 100 0.01"
ev bot; expect_rc "a case of the baseline that disappeared is a failure" 1 "$?"
has "the missing case is named" "$TMP/out" "are gone: d"
rm docs/evals/bot.baseline.json

# ---- budgets, and runs that are not results --------------------------------------------
conf enforce $'    latency_p95_ms: 50\n'; ev bot; expect_rc "over the latency budget" 1 "$?"
conf enforce $'    cost_per_case_usd: 0.005\n'; ev bot; expect_rc "over the cost budget" 1 "$?"
prompt "a 3 100 -" "b 3 100 0.001"; ev bot; expect_rc "a budget with an unreported cost is not met" 1 "$?"
conf enforce $'    eval_env: [TW_TEST_NO_SUCH_KEY]\n'
rm -f docs/evals/bot.result.json; ev bot; expect_rc "no key: exit 3" 3 "$?"
[ -e docs/evals/bot.result.json ] && bad "no key: nothing recorded" || ok "no key: nothing recorded"
conf enforce
prompt "EXIT 3 0 0"; ev bot; expect_rc "the runner has no model (exit 3): exit 3" 3 "$?"
prompt "a 3 100 0.01" "EXIT 1 0 0"; ev bot; expect_rc "a runner that died after passing cases is not a pass" 2 "$?"
prompt "a 3 100 0.01" "FLICKER 3 100 0.01"; ev bot; expect_rc "a case missing in one run is not a pass" 2 "$?"
prompt ""; : > prompts/system.txt; ev bot; expect_rc "no case printed: could not run" 2 "$?"

# ---- models -----------------------------------------------------------------------------
prompt "a 3 100 0.01" "b 3 100 0.01"
ev bot --models good,bad; expect_rc "model comparison runs" 0 "$?"
cat docs/evals/bot.models-*.md > "$TMP/models"
has "the table has a row per model" "$TMP/models" "| good | 1.000 | 100 | 0.01 | - |"
has "a worse model shows its failures" "$TMP/models" "| bad | 0.000 | 100 | 0.01 | a, b |"

# ---- the review gate ------------------------------------------------------------------------
prompt "a 3 100 0.01" "b 3 100 0.01"; git add -A; git commit -qm "chore: green prompt"
task_file docs/tasks/T-1.md T-1 NEEDS_REVIEW bug full; task_file docs/tasks/T-2.md T-2 NEEDS_REVIEW bug full
git add -A; git commit -qm "docs: tasks"
prompt "a 3 100 0.01" "b 0 100 0.01"; git commit -qam "feat(bot): T-1 shorter prompt"
echo x > README.txt; git add -A; git commit -qm "docs: T-2 readme"
rev() { CLAUDE_PROJECT_DIR="$P" hook_json Write s1 "file_path=$P/docs/tasks/$1.reviews/1.md" "content=$(review_text "$1" "$2")" @agent_id=a-rev @agent_type=code-reviewer | CLAUDE_PROJECT_DIR="$P" bash "$HOOKS/review-gate.sh"; }
expect_deny "a changed prompt without an eval: APPROVE refused" "$(rev T-1 APPROVE)" "has no eval of them"
expect_allow "a changed prompt without an eval: REQUEST_CHANGES passes" "$(rev T-1 REQUEST_CHANGES)"
ev bot; expect_deny "a prompt that lowers the pass rate: APPROVE refused" "$(rev T-1 APPROVE)" "does not pass"
expect_allow "a task that changed no prompt needs no eval" "$(rev T-2 APPROVE)"
prompt "a 3 100 0.01" "b 3 90 0.01"; git commit -qam "fix(bot): T-1 prompt"; ev bot
expect_allow "evaluated and passing: APPROVE passes" "$(rev T-1 APPROVE)"

# ---- the state guard ----------------------------------------------------------------------------
guard() { CLAUDE_PROJECT_DIR="$P" hook_json "$@" @agent_id=a-dev @agent_type=developer | CLAUDE_PROJECT_DIR="$P" bash "$HOOKS/review-gate.sh"; }
expect_deny "an agent cannot write the result" "$(guard Write s1 "file_path=$P/docs/evals/bot.result.json" "content={}")" "only by scripts/tw-eval"
expect_deny "nor through the shell" "$(guard Bash s1 "command=cp /tmp/x docs/evals/bot.baseline.json")" "only by scripts/tw-eval"
expect_deny "nor remove the baseline" "$(guard Bash s1 "command=rm docs/evals/bot.baseline.json")" "only by scripts/tw-eval"
expect_allow "running tw-eval is the way" "$(guard Bash s1 "command=scripts/tw-eval bot --accept")"
expect_allow "committing the result is allowed" "$(guard Bash s1 "command=git add docs/evals/bot.result.json && cat docs/evals/bot.result.json")"
expect_allow "another file in docs/evals is an ordinary doc" "$(guard Write s1 "file_path=$P/docs/evals/README.md" "content=x")"

# ---- the config -----------------------------------------------------------------------------------
bad_conf() { conf enforce "$2"; python3 -c "
import sys; sys.path.insert(0, 'scripts/hooks'); import _config
try: _config.eval_settings(_config.parse_yaml(open('.teamwright/config.yml').read())['areas'][0]); print('accepted')
except ValueError as e: print(e)" > "$TMP/out"; has "$1" "$TMP/out" "$3"; }
bad_conf "a repeat count that is no whole number is refused" $'    eval_repeats: 2.5\n' "eval_repeats must be a whole number"
bad_conf "a key's value in eval_env is refused" $'    eval_env: ["sk-not a name"]\n' "never their values"
printf 'version: 1\nmode: enforce\nareas:\n  - name: bot\n    eval_command: "x"\n' > "$TMP/c.yml"
python3 - "$KIT" "$TMP/c.yml" > "$TMP/out" 2>&1 <<'EOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("twi", sys.argv[1] + "/scripts/tw-install.py"); m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m); m.load_config(sys.argv[2])
EOF
has "the installer refuses eval_command without eval_paths" "$TMP/out" "eval_paths must list"

# ---- the metrics ------------------------------------------------------------------------------------
conf enforce; ev bot; git add -A; git commit -qm "feat(bot): T-1 eval"
python3 "$KIT/template/scripts/metrics/tw-metrics" --no-transcripts > "$TMP/out" 2>&1
has "metrics: pass rate per area from the committed results" "$TMP/out" "| bot | 1 | 1.0 → 1.0 |"

finish
