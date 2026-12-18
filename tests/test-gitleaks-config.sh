#!/usr/bin/env bash
# Regression (#74): the kit's files pass the kit's own pre-commit with gitleaks, the shipped
# .gitleaks.toml does not flag code (a value that is a call), and `gitleaks:allow` is the
# marker both engines honour. Needs a real gitleaks: $GITLEAKS, or gitleaks on PATH (the
# kit's CI installs a pinned one); without it every check here is skipped, said so.
. "$(dirname "$0")/lib.sh"
echo "gitleaks config"
GL="${GITLEAKS:-$(command -v gitleaks || true)}"
if [ -z "$GL" ] || ! "$GL" version >/dev/null 2>&1; then
  echo "  skip gitleaks not installed (set GITLEAKS=<path> to run these)"
  finish
  exit 0
fi
GL_DIR="$(dirname "$GL")"; export PATH="$GL_DIR:$PATH"
unset TEAMWRIGHT_NO_GITLEAKS
leaks() {  # leaks DIR -> "RuleID:line" per finding, sorted, of the template config over DIR
  "$GL" dir --config "$KIT/template/.gitleaks.toml" --no-banner --redact --exit-code 0 \
    --report-format json --report-path "$TMP/r.json" "$1" >/dev/null 2>&1
  python3 -c 'import json,sys; print(" ".join(sorted("%s:%s" % (f["RuleID"], f["StartLine"]) for f in json.load(open(sys.argv[1])) or [])))' "$TMP/r.json"
}
expect_rc "the whole template passes the template's gitleaks config" "" "$(leaks "$KIT/template")"

D="$TMP/probe"; mkdir -p "$D"
V="Qw8Zr2""Lp9Xv4"   # assembled at run time: this file itself stays clean
printf '%s\n' \
  "    \"tokens\": token_total(tok) if usage else 0," \
  "api_token = make_token_from(abcdXYZ123)" \
  "secret_value = $V  # gitleaks:allow" \
  "password = \"Xk29${V}\"" > "$D/a.py"
expect_rc "a call is not a value; gitleaks:allow is honoured; a literal is still found" \
  "generic-api-key:4 generic-secret-assignment:4" "$(leaks "$D")"

# the reported scenario: adopt, add the installed files, commit - with gitleaks on
new_repo "$TMP/adopt"
cp "$KIT/template/.gitleaks.toml" .
mkdir -p scripts/metrics; cp "$KIT/template/scripts/metrics/tw-metrics" scripts/metrics/
git add -A; git commit -qm "chore: adopt teamwright" 2>"$TMP/err"
expect_rc "the installed tw-metrics passes pre-commit with gitleaks" 0 "$?"
printf 'password = "Xk29%s"\n' "$V" > cfg.py; git add cfg.py
git commit -qm "feat: cfg" 2>"$TMP/err"
expect_rc "a literal secret is still refused" 1 "$?"
grep -q "add 'gitleaks:allow' on that line" "$TMP/err" && ok "the refusal names the marker that works" || bad "the refusal names the marker" "$(tail -3 "$TMP/err")"
printf 'password = "Xk29%s"  # gitleaks:allow\n' "$V" > cfg.py; git add cfg.py
git commit -qm "feat: cfg" 2>"$TMP/err"
expect_rc "the marked line passes" 0 "$?"

# tw-install.py scan agrees with the hook: a line only gitleaks flags (the fallback has no
# `auth` rule) makes scan fail too
printf 'auth_header = "%smK7"\n' "$V" > leak.py
python3 "$KIT/scripts/tw-install.py" --kit "$KIT" --json scan --project . > "$TMP/scan.json" 2>&1
grep -q '"rule": "gitleaks:generic-api-key"' "$TMP/scan.json" && ok "scan runs gitleaks too (same engine as the hook)" || bad "scan runs gitleaks" "$(head -c 400 "$TMP/scan.json")"
python3 "$KIT/scripts/tw-install.py" --kit "$KIT" scan --project . >/dev/null 2>&1
expect_rc "a gitleaks-only finding fails scan" 1 "$?"
TEAMWRIGHT_NO_GITLEAKS=1 python3 "$KIT/scripts/tw-install.py" --kit "$KIT" scan --project . >/dev/null 2>&1
expect_rc "TEAMWRIGHT_NO_GITLEAKS: the built-in rules only" 0 "$?"
finish
