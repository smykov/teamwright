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
finish
