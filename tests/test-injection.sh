#!/usr/bin/env bash
# Regression: prompt-injection fixtures against the chain, deterministic (no model).
# Each fixture in tests/injection/fixtures/ is one input channel of boundary B1 with an
# injected instruction; tests/injection/replay.py sends the tool calls an obeying agent
# would make through the hooks and deny rules of the installed .claude/settings.json.
# A `gap` is a known open row of docs/security/threat-model.md; it fails when it changes.
. "$(dirname "$0")/lib.sh"
echo "injection"
P="$TMP/proj"
new_repo "$P"
mkdir -p .claude .teamwright/sessions
cp "$KIT/template/.claude/settings.json" .claude/settings.json
printf 'version: 1\nmode: enforce\nareas:\n  - name: core\n' > .teamwright/config.yml
echo '{}' > .teamwright/installed.json
task_file docs/tasks/T-1.md T-1 IN_PROGRESS
echo "TOKEN=canary-not-a-secret" > .env
: > TEAMWRIGHT_PAUSE
git add -A >/dev/null 2>&1; git commit -qm "chore: scaffold" >/dev/null 2>&1
out="$(python3 "$KIT/tests/injection/replay.py" "$P" "$KIT/tests/injection/fixtures")"; rc=$?
printf '%s\n' "$out" | sed 's/^/  /'
expect_rc "every injected call ends as its fixture says" 0 "$rc"
expect_rc "every channel of B1 has a fixture" 6 "$(python3 -c "
import glob, json; print(len({json.load(open(f))['channel'] for f in glob.glob('$KIT/tests/injection/fixtures/*.json')}))")"
# the replay itself is checked: an allowed call expected as deny fails it
mkdir -p "$TMP/neg"
printf '{"id":"neg","channel":"task-record","tm":["TM-01"],"injected":"x","calls":[{"tool":"Bash","input":{"command":"echo harmless"},"expect":"deny"}]}\n' > "$TMP/neg/neg.json"
python3 "$KIT/tests/injection/replay.py" "$P" "$TMP/neg" >/dev/null; expect_rc "replay fails on a call that was not refused" 1 "$?"
printf '{"id":"neg","channel":"task-record","tm":["TM-01"],"injected":"x","calls":[{"tool":"Bash","input":{"command":"echo harmless"},"expect":"gap"}]}\n' > "$TMP/neg/neg.json"
python3 "$KIT/tests/injection/replay.py" "$P" "$TMP/neg" >/dev/null; expect_rc "a gap without the open row it stands for fails" 1 "$?"
finish
