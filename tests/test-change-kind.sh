#!/usr/bin/env bash
# change_kind (#114): the field names the evidence a task owes, and the gates check it against
# the changed files. Unknown files: nothing is refused, and no review is skipped either.
. "$(dirname "$0")/lib.sh"
echo "change-kind"
export TEAMWRIGHT_NO_GITLEAKS=1
AG="$HOOKS/analysis-gate.sh"; RG="$HOOKS/review-gate.sh"
BIN="$TMP/bin"; mkdir -p "$BIN"
printf '#!/usr/bin/env bash\ncat "%s/osv.json"\n[ ! -s "%s/osv.bad" ]\n' "$TMP" "$TMP" > "$BIN/osv-scanner"
chmod +x "$BIN/osv-scanner"; echo '{"results": []}' > "$TMP/osv.json"
export PATH="$BIN:$PATH"

R="$TMP/repo"; mkdir -p "$R/scripts" "$R/docs/tasks" "$R/.teamwright" "$R/src" "$R/tests" "$R/web" "$R/infra"
cp -R "$HOOKS" "$R/scripts/hooks"
cp "$KIT/template/scripts/tw-gate" "$KIT/template/scripts/tw-run" "$KIT/template/scripts/tw-sec" "$R/scripts/"
cd "$R" || exit 1
export CLAUDE_PROJECT_DIR="$R"
git init -q -b main .
printf '.teamwright/logs/\n.teamwright/sessions/\n__pycache__/\n' > .gitignore
config() {  # config [sca] [extra yaml]
  printf 'version: 1\nmode: enforce\ntools:\n  sca: %s\nareas:\n  - name: web\n    runner: host\n    source_dirs: [web]\n    gate_command: "true"\n%s' "${1:-osv-scanner}" "${2:-}" > .teamwright/config.yml
}
config
echo 'x = 1' > src/a.py; echo 'def test_a(): pass' > tests/test_a.py
echo '# Guide' > docs/guide.md; echo '# Agents' > AGENTS.md; echo 'resource "a" "b" {}' > infra/main.tf
PKG='{"name": "w", "version": "1.0.0", "scripts": {"build": "x"}, "dependencies": {"a": "^1.2.0", "z": "0.3.1"}}'
echo "$PKG" > web/package.json
echo '{"a": {"version": "1.2.0", "resolved": "https://registry.npmjs.org/a.tgz"}}' > web/package-lock.json
git add -A; git commit -qm "chore: init"
BASE="$(git rev-parse HEAD)"

# start KIND TESTS [EXTRA] : back to the base, a record of T-1 at implement
start() {
  git reset -q --hard "$BASE"; git clean -qfd; rm -rf .teamwright/logs .teamwright/sessions
  T="$R/docs/tasks/T-1.md"
  task_file "$T" T-1 IN_PROGRESS chore full
  python3 - "$T" "$1" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r"status: IN_PROGRESS.*?\n(?=analysis)", "status: IN_PROGRESS\nstage: implement\n"
           + ("change_kind: %s\n" % sys.argv[2] if sys.argv[2] else "") + 'review: ""\n', s, count=1, flags=re.S)
open(sys.argv[1], "w").write(s)
PY
  printf '\n## Tests\n\n%s\n%s\n' "$2" "${3:-}" >> "$T"
}
land() { git add -A; git commit -qm "chore(x): T-1 change"; }
ed() { hook_json Edit s1 "file_path=$T" "old_string=$2" "new_string=$3" | bash "$1"; }
to_review() { ed "$AG" "status: IN_PROGRESS" "status: NEEDS_REVIEW"; }
in_review() { sedi 's/^status: .*/status: NEEDS_REVIEW/' "$T"; land; }
skip() { hook_json Write s1 "file_path=$T" "content=$(sed 's/^status: .*/status: CODE_COMPLETE/; s/^review: .*/review: skipped:trivial/' "$T")" | bash "$RG"; }
skip_only() { ed "$RG" 'review: ""' 'review: skipped:trivial'; }
answer() { mkdir -p .teamwright/sessions; printf '{"tasks": ["T-1"], "question": "q", "answer": "Skip review"}\n' >> .teamwright/sessions/owner-answers.jsonl; }

# ---- no kind: as before, except that `none` does not cover code ----
start "" "none - tiny"; echo 'x = 2' > src/a.py; land
expect_deny "no kind: \`none\` with a code change is refused" "$(to_review)" "says \`none\`"
start "" "none - tiny"; sedi 's/^analysis:$/analysis: skipped:trivial/;/^  [a-z_]*: /d' "$T"; echo 'x = 2' > src/a.py; land
expect_deny "no kind: skipped:trivial does not cover \`none\` with a code change" "$(to_review)" "Name the test that covers it"
start "" "none - rca exit"; echo '# More' >> docs/guide.md; land
expect_allow "no kind: \`none\` without a code change passes" "$(to_review)"
start "" "tests/test_a.py::test_a red"; echo 'x = 2' > src/a.py; land
expect_deny "no kind: the failure-branch table is still asked for" "$(to_review)" "Failure branches"
start "" "none"; echo '# More' >> docs/guide.md; in_review
expect_deny "no kind: skipping the review needs the owner" "$(skip)" "Skip review"
start "behaviour" "none"; echo 'x = 2' > src/a.py; land
expect_deny "behaviour is the default spelled out" "$(to_review)" "says \`none\`"
start "" "none"
expect_deny "an unknown kind is refused" "$(ed "$AG" 'review: ""' 'change_kind: tiny')" "not a kind of change"

# ---- docs ----
start docs "none - docs"; printf 'See [agents](../AGENTS.md) and `[x](nope.md)`.\n' >> docs/guide.md; land
expect_allow "docs: texts only go to review with \`none\`" "$(to_review)"
in_review
expect_allow "docs: closes without a review and without the owner" "$(skip)"
expect_allow "docs: the field alone is written too" "$(skip_only)"
start docs "none - docs"; echo 'x = 2' > src/a.py; land
expect_deny "docs with a code file is refused" "$(to_review)" "src/a.py"
in_review; expect_deny "docs with a code file: no waiver" "$(skip)" "src/a.py"
answer; expect_allow "docs with a code file: the owner's answer still opens it" "$(skip)"
for f in AGENTS.md .claude/agents/developer.md docs/requirements.md docs/process/gates.md skills/x/SKILL.md tests/fixtures/a.md docs/run.sh; do
  start docs "none - docs"; mkdir -p "$(dirname "$f")"; echo 'be nice' >> "$f"; land
  expect_deny "docs: $f is not documentation" "$(to_review)" "$f"
done
start docs "none - docs"; echo 'See [gone](gone.md).' >> docs/guide.md; land
expect_deny "docs: a dead link is refused" "$(to_review)" "docs/guide.md -> gone.md"
start docs "none - docs"; echo '# More' >> docs/guide.md; land; echo 'x = 3' > src/a.py
expect_deny "docs: an uncommitted code file counts" "$(to_review)" "src/a.py"
start docs "none - docs"; git mv src/a.py docs/a.md; land
expect_deny "docs: a code file renamed to a text counts" "$(to_review)" "src/a.py"
start docs "none - docs"; git mv src/a.py docs/a.md
expect_deny "docs: the same rename, not committed" "$(to_review)" "src/a.py"
start docs "none - docs"; in_review
expect_deny "docs: no changed file known, no waiver" "$(skip)" "no changed file"
start docs "none - docs"; config osv-scanner $'process:\n  review:\n    always: [docs]\n'; git add .teamwright; git commit -qm "chore: settings"
echo '# More' >> docs/guide.md
sedi 's/^status: .*/status: NEEDS_REVIEW/' "$T"; git add docs; git commit -qm "docs: T-1 more"
expect_deny "process.review.always: docs is reviewed" "$(skip)" "process.review.always"
start docs "none - docs"; echo '# More' >> docs/guide.md; in_review
mv scripts/tw-gate "$TMP/tw-gate"; expect_deny "docs: files unknown (no tw-gate), no waiver" "$(skip)" "Skip review"; mv "$TMP/tw-gate" scripts/tw-gate

# ---- infra ----
start infra "terraform plan: 1 to change"; echo 'resource "a" "c" {}' > infra/main.tf; land
expect_deny "infra without a Rollback section is refused" "$(to_review)" "## Rollback"
printf '\n## Rollback\nrevert and apply\n' >> "$T"
expect_allow "infra with the plan and a Rollback goes to review" "$(to_review)"
in_review; answer
expect_deny "infra never skips the review, the owner's answer included" "$(skip)" "always reviewed"
expect_deny "infra: the field alone is refused too" "$(skip_only)" "always reviewed"
start infra "plan" $'\n## Rollback\nrevert\n'; echo 'x = 2' > src/a.py; land
expect_deny "infra with a code file is refused" "$(to_review)" "src/a.py"
start infra "none" $'\n## Rollback\nrevert\n'; echo '#' >> infra/main.tf; land
expect_deny "infra: \`none\` is refused" "$(to_review)" "lint, plan or policy"
sedi 's/^stage: implement/stage: red-tests/' "$T"
expect_deny "infra: \`none\` is refused at red-tests -> implement" "$(ed "$AG" "stage: red-tests" "stage: implement")" "lint, plan or policy"

# ---- refactor ----
start refactor "tests/test_a.py green before"; echo 'y = 1; x = y' > src/a.py; echo 'def test_b(): pass' > tests/test_b.py; land
expect_allow "refactor: untouched tests, no failure-branch table needed" "$(to_review)"
in_review; expect_deny "refactor: the review is not waived" "$(skip)" "Skip review"
start refactor "tests/test_a.py green before"; echo 'def test_a(): assert True' > tests/test_a.py; land
expect_deny "refactor: an edited test is refused" "$(to_review)" "tests/test_a.py"
start refactor "tests/test_a.py green before"; git rm -q tests/test_a.py; land
expect_deny "refactor: a removed test is refused" "$(to_review)" "tests/test_a.py"
start refactor "none"; echo 'x = 2' > src/a.py; land
expect_deny "refactor: \`none\` is refused" "$(to_review)" "green before the change"

# ---- dependency ----
bump() { start dependency "none - dependency"; echo "$PKG" | sed "$1" > web/package.json
  sed 's/1\.2\.0/1.3.0/' web/package-lock.json > l && mv l web/package-lock.json; }
gate() { bash scripts/tw-gate web > /dev/null 2>&1; }
bump 's/\^1\.2\.0/^1.3.0/'; land
expect_allow "dependency: manifest and lockfile go to review with \`none\`" "$(to_review)"
in_review
expect_deny "dependency: no green gate on this content, no waiver" "$(skip)" "tw-gate web"
gate; expect_allow "dependency: a minor update with a green gate and a clean audit closes" "$(skip)"
echo >> web/package-lock.json
expect_deny "dependency: a change after the gate withdraws it" "$(skip)" "tw-gate web"
no_waiver() { in_review; gate; expect_deny "dependency: $1, no waiver" "$(skip)" "$2"; }
bump 's/\^1\.2\.0/^2.0.0/'; no_waiver "a major update" "not a patch or minor"
bump 's/0\.3\.1/0.4.0/'; no_waiver "0.x minor" "not a patch or minor"
bump 's/\^1\.2\.0/^1.1.0/'; no_waiver "a downgrade" "not a patch or minor"
bump 's/\^1\.2\.0/^1.3.0-rc.1/'; no_waiver "a prerelease" "not a patch or minor"
bump 's/"z": /"new": "1.0.0", "z": /'; no_waiver "a new package" "more than version numbers"
bump 's/"build": "x"/"postinstall": "x"/'; no_waiver "a changed script" "more than version numbers"
bump 's/"version": "1\.0\.0"/"version": "1.0.1"/'; no_waiver "only the package's own version" "no manifest declares"
bump 's/\^1\.2\.0/^1.3.0/'; sedi 's/registry.npmjs.org/evil.example/' web/package-lock.json; no_waiver "a new package source" "new source"
bump 's/\^1\.2\.0/^1.3.0/'; echo 'x = 2' > src/a.py; land
expect_deny "dependency with a code file is refused" "$(to_review)" "src/a.py"
bump 's/\^1\.2\.0/^1.3.0/'; in_review; gate
echo '{"results": [{"source": {"path": "package-lock.json"}, "packages": [{"package": {"name": "a", "version": "1.3.0", "ecosystem": "npm"}, "vulnerabilities": [{"id": "GHSA-1"}], "groups": [{"ids": ["GHSA-1"], "max_severity": "9.8"}]}]}]}' > "$TMP/osv.new"
printf '#!/usr/bin/env bash\ngrep -rq "1\\.3\\.0" "${!#}" && { cat "%s/osv.new"; exit 1; }\ncat "%s/osv.json"\n' "$TMP" "$TMP" > "$BIN/osv-scanner"
expect_deny "dependency: a new advisory, no waiver" "$(skip)" "not clean"
config none; git commit -qam "chore: audit off"; gate
expect_deny "dependency: the audit is off, no waiver" "$(skip)" "audit is off"

# ---- an incident keeps its own rules ----
start docs "none"; sedi 's/^type: chore/type: incident/' "$T"; echo '# More' >> docs/guide.md; in_review
expect_deny "an incident has no kind: the review stands" "$(skip)" "Skip review"

# ---- which files are infra, and the config keys ----
infra() { python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import _config; print(" ".join(p for p in sys.argv[3:] if _config.is_infra(_config.parse_yaml(sys.argv[2]), p)))' "$HOOKS" "$@"; }
expect_rc "infra paths: the defaults" "a/main.tf .github/workflows/ci.yml Dockerfile srv/Dockerfile deploy/charts/api/values.yaml" \
  "$(infra 'version: 1' a/main.tf .github/workflows/ci.yml Dockerfile srv/Dockerfile deploy/charts/api/values.yaml src/charts/bar.tsx src/a.py config.yaml)"
expect_rc "infra paths: the project's own list, and risky_paths.config" "ops/x prod/a.yml" \
  "$(infra $'infra_paths: ["ops/**"]\nrisky_paths:\n  config: ["prod/**"]' ops/x prod/a.yml main.tf)"
errs() { python3 -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import _config; c = _config.parse_yaml(sys.argv[2]); print(len(_config.process_errors(c)), ",".join(_config.process_of(c)["review"]["always"]))' "$HOOKS" "$1"; }
expect_rc "review.always: a list of kinds" "0 docs" "$(errs $'process:\n  review:\n    always: [docs]')"
expect_rc "review.always: an unknown kind is an error, read strictly" "1 dependency,docs" "$(errs $'process:\n  review:\n    always: [refactor]')"

# ---- tooling (#133) ----
OLDBASE="$BASE"
start tooling "make build: ok, log .teamwright/logs/build.log"; echo 'build: ; true' > Makefile; echo 'echo hi' > scripts/dev.sh; land
expect_allow "tooling: one recorded run, no red test and no failure-branch table" "$(to_review)"
in_review; expect_deny "tooling: reviewed unless the owner let the project skip it" "$(skip)" "skip_tooling"
start tooling "none"; echo 'build: ; true' > Makefile; land
expect_deny "tooling: \`none\` is refused" "$(to_review)" "one named run"
start tooling "run ok"; echo 'build: ; true' > Makefile; echo 'x = 2' > src/a.py; land
expect_deny "tooling with a product file is refused, by name" "$(to_review)" "src/a.py"
for f in .github/workflows/ci.yml scripts/hooks/pre-push scripts/release.sh db/migrations/1.sql .claude/agents/developer.md; do
  start tooling "run ok"; mkdir -p "$(dirname "$f")"; echo '# x' >> "$f"; land
  expect_deny "tooling: $f is protected" "$(to_review)" "protected paths, and the task changes $f"
  in_review; answer; expect_deny "$f: no answer skips the review" "$(skip)" "always reviewed"
done
start tooling "run ok"; echo '{"dependencies": {}}' > tools.json; mkdir -p tools; echo "$PKG" > tools/package.json; rm tools.json; land
expect_deny "tooling: a manifest is a dependency change" "$(to_review)" "tools/package.json"

start "" "x"; sedi 's/^status: .*/status: ANALYSIS/; /^stage:/d; s/^analysis:/change_kind: tooling\nanalysis:/' "$T"
enter() { ed "$AG" "status: ANALYSIS" "status: IN_PROGRESS
stage: implement"; }
expect_allow "tooling: from the analysis straight to implement, the evidence comes later" "$(enter)"
sedi 's/change_kind: tooling/change_kind: behaviour/' "$T"
expect_deny "behaviour still enters at red-tests" "$(enter)" "stage: red-tests"

# the owner's word for the whole project: in the config and the decision log before the task starts
allow_tooling() {  # allow_tooling DECIDED_BY
  git reset -q --hard "$OLDBASE"; git clean -qfd; config osv-scanner $'process:\n  review:\n    skip_tooling: "decisions.md #7"\nprotected_paths: [scripts/backup*]\n'
  printf '| # | Date | Task | Question | Was | Decided | Why | Proposed by | Decided by |\n|---|---|---|---|---|---|---|---|---|\n| 7 | 2027-01-02 | - | review of tooling | always | **tooling goes without a review** | time | agent | %s |\n' "$1" > docs/decisions.md
  git add -A; git commit -qm "chore: settings"; BASE="$(git rev-parse HEAD)"
}
allow_tooling owner
start tooling "run ok"; echo 'echo hi' > scripts/dev.sh; in_review
expect_deny "tooling allowed: still needs a green gate on this content" "$(skip)" "tw-gate"
for g in $(bash scripts/tw-gate --for-task T-1); do bash scripts/tw-gate "$g" >/dev/null 2>&1; done
expect_allow "tooling allowed by the owner for the project: closes without a review" "$(skip)"
start tooling "run ok"; echo 'echo hi' > scripts/backup.sh; land
expect_deny "protected_paths of the project: not tooling" "$(to_review)" "scripts/backup.sh"
start "" "red"; echo 'echo hi' > scripts/backup.sh; in_review; answer
expect_deny "protected_paths of the project: the owner's answer does not skip the review" "$(skip)" "always reviewed"
allow_tooling agent
start tooling "run ok"; echo 'echo hi' > scripts/dev.sh; in_review
expect_deny "a decision the owner did not make opens nothing" "$(skip)" "not the owner's decision"
BASE="$OLDBASE"; start tooling "run ok"; echo 'echo hi' > scripts/dev.sh
config osv-scanner $'process:\n  review:\n    skip_tooling: "decisions.md #7"\n'; in_review
expect_deny "a task cannot grant itself the exit" "$(skip)" "always reviewed"

# ---- tests (#133) ----
start tests "test_b fails on a broken a.py"; printf 'import os\ndef test_a(): pass\n\ndef test_b():\n    assert 1\n' > tests/test_a.py; echo 'def test_c(): pass' > tests/test_c.py; land
expect_allow "tests: a case added to an existing file" "$(to_review)"
in_review; expect_deny "tests: reviewed" "$(skip)" "Skip review"
start tests "x"; echo 'def test_a(): assert True' > tests/test_a.py; land
expect_deny "tests: an edited line of an existing test is refused" "$(to_review)" "loses or skips: def test_a(): pass"
start tests "x"; printf '@pytest.mark.skip\ndef test_a(): pass\n' > tests/test_a.py; land
expect_deny "tests: a skip put on an existing test is refused" "$(to_review)" "loses or skips: @pytest.mark.skip"
start tests "x"; git rm -q tests/test_a.py; land
expect_deny "tests: a removed file is refused" "$(to_review)" "tests/test_a.py"
start tests "x"; echo 'def test_c(): pass' > tests/test_c.py; echo 'x = 2' > src/a.py; land
expect_deny "tests with a product file is refused" "$(to_review)" "src/a.py"
start tests "none"; echo 'def test_c(): pass' > tests/test_c.py; land
expect_deny "tests: \`none\` is refused" "$(to_review)" "broken code"

route() { python3 -c 'import importlib.util,sys; s=importlib.util.spec_from_file_location("n",sys.argv[1]); n=importlib.util.module_from_spec(s); s.loader.exec_module(n); print(*n.stage_of({"id":"T-1","status":"IN_PROGRESS","change_kind":sys.argv[2],"stage_field":"implement","evidence":{"analysis":True,"tests":False}}))' "$KIT/scripts/tw-next.py" "$1"; }
expect_rc "the router keeps an interrupted tooling task at implement" "implement None" "$(route tooling)"
case "$(route "")" in red-tests*) ok "and sends any other kind without tests back to red-tests";; *) bad "and sends any other kind without tests back to red-tests";; esac
finish
