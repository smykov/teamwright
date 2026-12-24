#!/usr/bin/env bash
# Regression: scripts/tw-sec (lockfile rule + dependency audit, new findings only) and the
# lockfile rule of the pre-commit hook. The audit tool is a stub on PATH that reports what
# the lockfile in the scanned directory names, so no network and no real scanner.
. "$(dirname "$0")/lib.sh"
echo "tw-sec"
export TEAMWRIGHT_NO_GITLEAKS=1
BIN="$TMP/bin"; mkdir -p "$BIN"
# osv-scanner stub: every line `vuln <id> <severity> <pkg>` in a package-lock.json under the
# scanned directory is a finding, in the OSV-Scanner JSON shape; exit 1 when any, else 0.
cat > "$BIN/osv-scanner" <<'SH'
#!/usr/bin/env bash
echo "$*" >> "${OSV_CALLS:-/dev/null}"
dir="${!#}"
python3 - "$dir" <<'PY'
import json, os, sys
res = []
for d, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        if f != "package-lock.json":
            continue
        pk = []
        for line in open(os.path.join(d, f)):
            p = line.split()
            if len(p) == 4 and p[0] == "vuln":
                pk.append({"package": {"name": p[3], "version": "1.0.0", "ecosystem": "npm"},
                           "vulnerabilities": [{"id": p[1]}],
                           "groups": [{"ids": [p[1]], "max_severity": p[2]}]})
        res.append({"source": {"path": f}, "packages": pk})
print(json.dumps({"results": res}))
sys.exit(1 if any(r["packages"] for r in res) else 0)
PY
SH
chmod +x "$BIN/osv-scanner"
export PATH="$BIN:$PATH" OSV_CALLS="$TMP/osv.calls"

new_repo "$TMP/repo"
cp "$KIT/template/scripts/tw-sec" scripts/
mkdir -p .teamwright web
printf 'version: 1\ntools:\n  sca: osv-scanner\n' > .teamwright/config.yml
printf '{"name": "w", "dependencies": {"a": "1.0.0"}}\n' > web/package.json
printf 'lock v1\nvuln GHSA-old 7.5 a\n' > web/package-lock.json
git add -A; git commit -qm "chore: init" || exit 1
sec() { python3 scripts/tw-sec "$@" > "$TMP/out" 2>&1; }

# ---- pre-commit: lockfile rule ----
printf '{"name": "w", "dependencies": {"a": "1.0.0", "b": "^2"}}\n' > web/package.json
git add web/package.json; git commit -qm "feat: T-1 add b" 2>"$TMP/err"
expect_rc "pre-commit: a dependency added without its lockfile is refused" 1 "$?"
grep -q "web/package.json changes its dependencies, but web/package-lock.json" "$TMP/err" && ok "pre-commit names the manifest and the lockfile" || bad "pre-commit names the manifest and the lockfile" "$(cat "$TMP/err")"
git checkout -q -- web/package.json; git reset -q
printf '{"name": "w", "version": "2.0.0", "dependencies": {"a": "1.0.0"}}\n' > web/package.json
git add web/package.json; git commit -qm "chore: T-1 bump version" 2>"$TMP/err"
expect_rc "pre-commit: a manifest edit that leaves the dependencies alone passes" 0 "$?"
mkdir -p lib; printf '[package]\nname="x"\n[dependencies]\nserde="1"\n' > lib/Cargo.toml
git add lib; git commit -qm "feat: T-2 crate" 2>"$TMP/err"
expect_rc "pre-commit: a manifest without any lockfile next to it is not checked" 0 "$?"

# ---- tw-sec ----
sec; expect_rc "whole tree: an old finding at or above the threshold blocks" 1 "$?"
grep -q "HIGH GHSA-old in npm:a@1.0.0" "$TMP/out" && ok "the finding is named with its package" || bad "finding named" "$(cat "$TMP/out")"
git checkout -q -b task/T-5
printf 'x\n' > web/notes.txt; git add -A; git commit -qm "feat(web): T-5 notes"
: > "$OSV_CALLS"
sec --for-task T-5; expect_rc "a task that changes no dependency: nothing new to audit" 0 "$?"
[ ! -s "$OSV_CALLS" ] && ok "no dependency change: the tool is not even run" || bad "tool not run"
printf '{"name": "w", "dependencies": {"a": "1.0.0", "c": "1"}}\n' > web/package.json
printf 'lock v2\nvuln GHSA-old 7.5 a\nvuln GHSA-low 3.1 c\n' > web/package-lock.json
git add -A; git commit -qm "feat(web): T-5 add c"
sec --for-task T-5; expect_rc "a new finding below the threshold does not block; the old one is not counted" 0 "$?"
grep -q "1 new finding(s), 0 at or above high; 1 already there" "$TMP/out" && ok "summary: new, blocking, old" || bad "summary" "$(cat "$TMP/out")"
printf 'lock v3\nvuln GHSA-old 7.5 a\nvuln GHSA-low 3.1 c\nvuln GHSA-new 9.8 c\n' > web/package-lock.json
sec --for-task T-5; expect_rc "a new finding at or above the threshold blocks (uncommitted too)" 1 "$?"
grep -q "CRITICAL GHSA-new" "$TMP/out" && ok "9.8 is critical" || bad "9.8 is critical" "$(cat "$TMP/out")"
printf 'lock v3\nvuln GHSA-old 7.5 a\nvuln MAL-2026-1 - c\n' > web/package-lock.json
sec --for-task T-5; expect_rc "a known malicious package blocks without a score" 1 "$?"
printf 'version: 1\ntools:\n  sca: osv-scanner\nsecurity:\n  threshold: critical\n' > .teamwright/config.yml
printf 'lock v3\nvuln GHSA-old 7.5 a\nvuln GHSA-h 8.0 c\n' > web/package-lock.json
sec --for-task T-5; expect_rc "security.threshold: critical lets a high one through" 0 "$?"
printf 'version: 1\ntools:\n  sca: osv-scanner\n' > .teamwright/config.yml
git checkout -q -- web/package-lock.json
sec --for-diff main; expect_rc "--for-diff BASE: the same comparison" 0 "$?"
sec --for-diff nope; expect_rc "--for-diff: unknown base exits 2" 2 "$?"
printf '{"name": "w", "dependencies": {"a": "1.0.0", "c": "1", "d": "1"}}\n' > web/package.json
sec --for-task T-5; expect_rc "tw-sec: the lockfile rule over the working tree" 1 "$?"
grep -q "web/package.json changes its dependencies without web/package-lock.json" "$TMP/out" && ok "lockfile rule named" || bad "lockfile rule named" "$(cat "$TMP/out")"
git checkout -q -- web/package.json
( PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -v "^$BIN$" | paste -sd: -)"; python3 scripts/tw-sec --for-diff HEAD > "$TMP/out" 2>&1 ); rc=$?
expect_rc "no change to audit: a missing tool does not matter" 0 "$rc"
echo "vuln GHSA-x 7.0 c" >> web/package-lock.json
( PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -v "^$BIN$" | paste -sd: -)"; python3 scripts/tw-sec --for-task T-5 > "$TMP/out" 2>&1 ); rc=$?
expect_rc "the configured tool missing: exit 3, not a pass" 3 "$rc"
grep -q "osv-scanner is not installed" "$TMP/out" && ok "exit 3 names the tool" || bad "exit 3 names the tool" "$(cat "$TMP/out")"
git checkout -q -- web/package-lock.json
printf 'version: 1\ntools:\n  sca: none\n' > .teamwright/config.yml
sec; expect_rc "tools.sca: none: no audit" 0 "$?"
printf 'version: 1\ntools:\n  sca: custom\nsecurity:\n  sca_command: "printf %%s \\"X-1\\thigh\\tpkg\\n\\" ; true {dir}"\n  sca_format: lines\n' > .teamwright/config.yml
sec; expect_rc "any tool through sca_command and the lines format" 1 "$?"
grep -q "HIGH X-1 in pkg" "$TMP/out" && ok "lines format parsed" || bad "lines format parsed" "$(cat "$TMP/out")"
ls .teamwright/logs/sec/*.json >/dev/null 2>&1 && ok "a report is written to .teamwright/logs/sec/" || bad "report written"
# ---- SAST (issue #57): new findings only, exceptions ----
# semgrep stub: every line with `DANGER(<SEVERITY>)` in a file under the scanned directory is
# a finding of rule r.danger, in Semgrep's JSON shape, with absolute paths.
cat > "$BIN/semgrep" <<'SH'
#!/usr/bin/env bash
dir="${!#}"
python3 - "$dir" <<'PY'
import json, os, re, sys
res = []
for d, _, fs in os.walk(sys.argv[1]):
    for f in sorted(fs):
        p = os.path.join(d, f)
        for n, line in enumerate(open(p, errors="replace"), 1):
            m = re.search(r"DANGER\((\w+)\)", line)
            if m:
                res.append({"check_id": "r.danger", "path": p, "start": {"line": n},
                            "extra": {"severity": m.group(1), "message": "dangerous call"}})
print(json.dumps({"results": res, "errors": []}))
PY
SH
chmod +x "$BIN/semgrep"
git checkout -q main
printf 'version: 1\ntools:\n  sast: semgrep\n' > .teamwright/config.yml
mkdir -p src; printf 'a = 1\nold = DANGER(ERROR)\n' > src/app.py
git add -A; git commit -qm "chore: sast base"
git checkout -q -b task/T-7
printf 'x\n' > src/other.txt; git add -A; git commit -qm "feat: T-7 other"
sec --for-task T-7; expect_rc "sast: a finding already at the base is not counted" 0 "$?"
printf 'b = 2\nc = 3\na = 1\nold = DANGER(ERROR)\n' > src/app.py
git add -A; git commit -qm "feat: T-7 move"
sec --for-task T-7; expect_rc "sast: a moved line with an old finding is not new" 0 "$?"
grep -q "0 new finding(s) in 2 changed file(s), 0 at or above high; 1 already there" "$TMP/out" && ok "sast summary counts the old one" || bad "sast summary" "$(cat "$TMP/out")"
printf 'b = 2\nc = DANGER(ERROR)\na = 1\nold = DANGER(ERROR)\n' > src/app.py
sec --for-task T-7; expect_rc "sast: a new ERROR finding blocks (uncommitted too)" 1 "$?"
grep -q "HIGH r.danger at src/app.py:2 - dangerous call" "$TMP/out" && ok "sast finding named with file and line" || bad "sast finding named" "$(cat "$TMP/out")"
printf 'b = 2\nc = DANGER(WARNING)\na = 1\nold = DANGER(ERROR)\n' > src/app.py
sec --for-task T-7; expect_rc "sast: a new WARNING is medium, under the high threshold" 0 "$?"
printf 'b = 2\nc = DANGER(ERROR)\na = 1\nold = DANGER(ERROR)\n' > src/app.py
printf 'exceptions:\n  - id: r.danger\n    path: "src/*.py"\n    reason: input is a constant\n    expires: 2999-01-01\n' > .teamwright/sec-exceptions.yml
sec --for-task T-7; expect_rc "sast: the owner's exception lets the finding through" 0 "$?"
grep -q "excepted by the owner until 2999-01-01: r.danger src/app.py:2 (input is a constant)" "$TMP/out" && ok "the excepted finding is still reported" || bad "excepted reported" "$(cat "$TMP/out")"
printf 'exceptions:\n  - id: r.danger\n    path: "lib/*"\n    reason: other place\n    expires: 2999-01-01\n' > .teamwright/sec-exceptions.yml
sec --for-task T-7; expect_rc "sast: an exception for another path does not apply" 1 "$?"
printf 'exceptions:\n  - id: r.danger\n    reason: old\n    expires: 2000-01-01\n' > .teamwright/sec-exceptions.yml
sec --for-task T-7; expect_rc "an expired exception is not applied" 1 "$?"
grep -q "exception r.danger expired on 2000-01-01: not applied" "$TMP/out" && ok "the expired exception is reported" || bad "expired reported" "$(cat "$TMP/out")"
printf 'exceptions:\n  - id: r.danger\n    expires: 2999-01-01\n' > .teamwright/sec-exceptions.yml
sec --for-task T-7; expect_rc "an exception without a reason is not applied" 1 "$?"
grep -q "exception r.danger not applied: missing reason" "$TMP/out" && ok "the incomplete exception is reported" || bad "incomplete reported" "$(cat "$TMP/out")"
rm -f .teamwright/sec-exceptions.yml
( PATH="$(printf '%s' "$PATH" | tr ':' '\n' | grep -v "^$BIN$" | paste -sd: -)"; python3 scripts/tw-sec --for-task T-7 > "$TMP/out" 2>&1 ); rc=$?
expect_rc "sast: the configured tool missing: exit 3" 3 "$rc"
grep -q "semgrep is not installed" "$TMP/out" && ok "sast exit 3 names the tool" || bad "sast exit 3 names the tool" "$(cat "$TMP/out")"
printf 'version: 1\ntools:\n  sast: custom\nsecurity:\n  sast_command: "printf %%s \\"R-1\\tERROR\\tsrc/app.py:2\\n\\" ; true {dir}"\n  sast_format: lines\n' > .teamwright/config.yml
sec --for-diff main; expect_rc "sast: any tool through sast_command and the lines format" 1 "$?"
grep -q "HIGH R-1 at src/app.py:2" "$TMP/out" && ok "sast lines format parsed" || bad "sast lines format" "$(cat "$TMP/out")"
printf 'version: 1\ntools:\n  sca: osv-scanner\n' > .teamwright/config.yml
printf 'exceptions:\n  - id: GHSA-new\n    package: c\n    reason: not reachable\n    expires: 2999-01-01\n' > .teamwright/sec-exceptions.yml
git checkout -q -- src/app.py; git checkout -q task/T-5
printf 'lock v3\nvuln GHSA-old 7.5 a\nvuln GHSA-new 9.8 c\n' > web/package-lock.json
sec --for-task T-5; expect_rc "sca: the owner's exception for the package lets it through" 0 "$?"
printf 'exceptions:\n  - id: GHSA-new\n    package: other\n    reason: not reachable\n    expires: 2999-01-01\n' > .teamwright/sec-exceptions.yml
sec --for-task T-5; expect_rc "sca: an exception for another package does not apply" 1 "$?"
rm -f .teamwright/sec-exceptions.yml; git checkout -q -- web/package-lock.json
# ---- the metrics line (#57)
new_repo "$TMP/rec"; cp "$KIT/template/scripts/tw-sec" scripts/; mkdir -p .teamwright web
printf 'version: 1\ntools:\n  sca: osv-scanner\n' > .teamwright/config.yml
printf '{"dependencies": {}}\n' > web/package.json; printf 'lock\n' > web/package-lock.json
git add -A; git commit -qm "chore: init"; git checkout -q -b task/T-5
printf '{"dependencies": {"left": "1"}}\n' > web/package.json; printf 'lock\nvuln GHSA-new 9.8 left\n' > web/package-lock.json
git add -A; git commit -qm "feat(web): T-5 left"
sec --for-task T-5
rec() { tail -1 .teamwright/logs/sec.jsonl | python3 -c "import json,sys; r=json.loads(sys.stdin.read()); print($1)"; }
expect_rc "one line per run: task, exit, states, counts" "sec T-5 1 osv-scanner 1 1 off" \
  "$(rec "r['event'], r['task'], r['exit'], r['sca']['state'], len(r['sca']['new']), len(r['sca']['blocking']), r['sast']['state']" | tr -d "(),'")"
grep -qE 'GHSA|left|package' .teamwright/logs/sec.jsonl && bad "the metrics line names no finding" "$(cat .teamwright/logs/sec.jsonl)" || ok "the metrics line names no finding"

finish
