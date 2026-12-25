#!/usr/bin/env bash
# Regression (#37): scripts/tw-gate takes a green run of the area's `ci_gate` workflow at HEAD
# in place of the gate - on a clean tree, with .github/workflows as on the delivery branch, as
# GitHub reports it - and runs the gate in every other case, saying why. gh is a fake that
# answers `run list` from $FAKE_RUNS.
. "$(dirname "$0")/lib.sh"
echo "tw-gate: a green CI run in place of the gate"
P="$TMP/proj"; mkdir -p "$P/.teamwright" "$P/scripts" "$P/app" "$P/.github/workflows" "$TMP/bin"
cp -R "$HOOKS" "$P/scripts/hooks"
cp "$KIT/template/scripts/tw-run" "$KIT/template/scripts/tw-gate" "$P/scripts/"
cat > "$P/.teamwright/config.yml" <<YML
version: 1
areas:
  - name: app
    source_dirs: [app]
    gate_command: "echo run >> $TMP/app.runs"
    ci_gate: ci.yml
  - name: plain
    source_dirs: [app]
    gate_command: "echo run >> $TMP/plain.runs"
YML
cat > "$TMP/bin/gh" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
[ -n "${GH_FAIL:-}" ] && { echo "$GH_FAIL" >&2; exit 1; }
printf '%s\n' "${FAKE_RUNS:-[]}"
SH
chmod +x "$TMP/bin/gh"
export TW_GH="$TMP/bin/gh" GH_LOG="$TMP/gh.log"; : > "$GH_LOG"
cd "$P" || exit 1
printf '.teamwright/logs/\n' > .gitignore
echo one > app/a.txt; echo 'on: push' > .github/workflows/ci.yml
git init -q -b main . && git add -A && git commit -qm init
HEAD_SHA="$(git rev-parse HEAD)"
runs_at() {  # runs_at STATUS CONCLUSION SHA
  printf '[{"databaseId":7,"status":"%s","conclusion":"%s","url":"https://ci/7","headSha":"%s","createdAt":"2026-01-01T00:00:00Z"}]' "$1" "$2" "$3"
}
gate() { rm -rf .teamwright/logs/gate; bash scripts/tw-gate "$@" 2>&1; }
runs() { if [ -f "$TMP/$1.runs" ]; then wc -l < "$TMP/$1.runs" | tr -d ' '; else echo 0; fi; }

# ---- green at HEAD: PASS from CI, the gate does not run ----
FAKE_RUNS="$(runs_at completed success "$HEAD_SHA")"; export FAKE_RUNS
out="$(gate app)"; rc=$?
expect_rc "green run at HEAD: exit 0, the gate not run" "0 0" "$rc $(runs app)"
printf '%s' "$out" | grep -q "^PASS (ci: ci.yml green at ${HEAD_SHA:0:10}, https://ci/7; .github/workflows as on main)" \
  && ok "green run at HEAD: the PASS names the run" || bad "green run at HEAD: the PASS names the run" "$out"
grep -q "\"cached_from\": \"ci: https://ci/7\"" .teamwright/logs/gate/runs.jsonl \
  && ok "the CI answer is in runs.jsonl" || bad "the CI answer is in runs.jsonl"
grep -q -- "--workflow ci.yml --commit $HEAD_SHA" "$GH_LOG" && ok "asks for this workflow at this commit" \
  || bad "asks for this workflow at this commit" "$(cat "$GH_LOG")"
: > "$GH_LOG"; out="$(gate plain)"
expect_rc "an area without ci_gate never asks GitHub" "0 1" "$(wc -l < "$GH_LOG" | tr -d ' ') $(runs plain)"

# ---- every other case: one line why, then the gate ----
refused() {  # refused DESC WHY-PATTERN [gate args...]
  local desc="$1" pat="$2" before out rc; shift 2
  before="$(runs app)"
  out="$(gate app "$@")"; rc=$?
  if [ "$rc" = 0 ] && [ "$(runs app)" = $((before + 1)) ] && printf '%s' "$out" | grep -q "ci_gate ci.yml not used ($pat" ; then
    ok "$desc: the gate runs, and says why"
  else
    bad "$desc: the gate runs, and says why" "$out"
  fi
}
FAKE_RUNS="$(runs_at completed failure "$HEAD_SHA")"; export FAKE_RUNS; refused "red run" "ci.yml at ${HEAD_SHA:0:10}: failure"
FAKE_RUNS="$(runs_at in_progress "" "$HEAD_SHA")"; export FAKE_RUNS; refused "run still going" "ci.yml at ${HEAD_SHA:0:10} is in_progress"
FAKE_RUNS="$(runs_at completed cancelled "$HEAD_SHA")"; export FAKE_RUNS; refused "cancelled run" "ci.yml at ${HEAD_SHA:0:10}: cancelled"
FAKE_RUNS="$(runs_at completed success ffffffffffffffffffffffffffffffffffffffff)"; export FAKE_RUNS; refused "green run of another commit" "no run of ci.yml"
FAKE_RUNS="$(runs_at completed success "$HEAD_SHA")"; export FAKE_RUNS
GH_FAIL="gh auth login" refused "gh not logged in" "gh auth login"
TW_GH="$TMP/bin/no-such-gh" refused "gh not installed" "gh is not installed"
echo two > app/a.txt; refused "uncommitted changes" "uncommitted changes"; git checkout -q app/a.txt
echo stray > app/new.txt; refused "an untracked file" "uncommitted changes"; rm app/new.txt
git checkout -q -b task/T-1; echo 'on: [push, workflow_dispatch]' > .github/workflows/ci.yml; git commit -qam "ci: edited on the task branch"
FAKE_RUNS="$(runs_at completed success "$(git rev-parse HEAD)")"; export FAKE_RUNS
refused "workflows edited on the task branch" ".github/workflows differ from main"
git checkout -q main
FAKE_RUNS="$(runs_at completed success "$HEAD_SHA")"; export FAKE_RUNS
before="$(runs app)"; out="$(gate app --fresh)"
expect_rc "--fresh: the gate runs, GitHub is not asked" "$((before + 1)) 0" "$(runs app) $(printf '%s' "$out" | grep -c 'ci_gate')"
# inside Claude Code only the gh on PATH counts: here one that is not logged in, while TW_GH says green
mkdir -p "$TMP/pathgh"; printf '#!/bin/sh\necho "path gh: not logged in" >&2; exit 1\n' > "$TMP/pathgh/gh"; chmod +x "$TMP/pathgh/gh"
CLAUDECODE=1 PATH="$TMP/pathgh:$PATH" refused "inside Claude Code TW_GH is not honoured" "path gh: not logged in"

# ---- a result does not cross jobs (#111) ----
unset FAKE_RUNS
keep() { bash scripts/tw-gate plain 2>&1; }   # keeps .teamwright/logs, as a cache or a kept workspace does
rm -rf .teamwright/logs/gate; n0="$(runs plain)"
GITHUB_RUN_ID=1 GITHUB_JOB=stage keep >/dev/null
out="$(GITHUB_RUN_ID=1 GITHUB_JOB=stage keep)"
expect_rc "the same job reuses its own PASS" "$((n0 + 1)) 1" "$(runs plain) $(printf '%s' "$out" | grep -c '^PASS (cached')"
out="$(GITHUB_RUN_ID=2 GITHUB_JOB=stage keep)"
expect_rc "a PASS another job left is not used: the gate runs" "$((n0 + 2)) 1" "$(runs plain) $(printf '%s' "$out" | grep -c 'comes from another job')"
rm -rf .teamwright/logs/gate; keep >/dev/null; n1="$(runs plain)"
GITHUB_RUN_ID=3 keep >/dev/null; expect_rc "nor one written outside CI" "$((n1 + 1))" "$(runs plain)"
rm -rf .teamwright/logs/gate; keep >/dev/null; n2="$(runs plain)"; keep >/dev/null
expect_rc "outside CI nothing changes" "$n2" "$(runs plain)"

# ---- gate_cold: no build cache of an earlier job ----
cat >> .teamwright/config.yml <<YML
  - name: cold
    source_dirs: [app]
    gate_cold: true
    gate_command: "echo \"root=\${TW_CACHE_ROOT:-none}\" >> $TMP/cold.txt"
YML
TW_CACHE_ROOT="$TMP/warm" GITHUB_RUN_ID=4 bash scripts/tw-gate cold >/dev/null 2>&1
grep -q '^root=.*tw-cold\.' "$TMP/cold.txt" && ok "gate_cold in CI: an empty cache root" || bad "gate_cold in CI" "$(cat "$TMP/cold.txt")"
: > "$TMP/cold.txt"; TW_CACHE_ROOT="$TMP/warm" bash scripts/tw-gate cold --fresh >/dev/null 2>&1
expect_rc "gate_cold outside CI keeps the cache" "root=$TMP/warm" "$(cat "$TMP/cold.txt")"
finish
