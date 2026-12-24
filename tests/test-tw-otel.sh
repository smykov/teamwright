#!/usr/bin/env bash
# Regression: scripts/tw-otel - the hook journal as OpenTelemetry events, sent to a local
# collector (a small HTTP server here), and what must never be in them.
. "$(dirname "$0")/lib.sh"
echo "tw-otel"
P="$TMP/shop"; mkdir -p "$P/scripts/metrics" "$P/.teamwright" "$P/docs/tasks" "$P/src"; cd "$P" || exit 1
git init -q -b main .
cp -R "$HOOKS" scripts/hooks; cp "$KIT/template/scripts/tw-otel" scripts/
cp "$KIT/template/scripts/metrics/tw-metrics" "$KIT/template/scripts/metrics/teamwright-metrics" scripts/metrics/
printf 'version: 1\nmode: enforce\nareas:\n  - name: api\n    source_dirs: [src]\n  - name: web\n    source_dirs: [web]\n' > .teamwright/config.yml
printf '{"@kit": {"plugin": "teamwright", "version": "9.9.9"}}' > .teamwright/installed.json
task_file docs/tasks/T-7.md T-7 IN_PROGRESS bug full
sed -i.bak 's|^\( *seam:\).*|\1 src/secret-module/pay.py|' docs/tasks/T-7.md; rm -f docs/tasks/T-7.md.bak
echo T-7 > .teamwright/current-task

# ---- the collector: appends each request body to $GOT; answers with the code in $TMP/code ----
GOT="$TMP/got"; : > "$GOT"; echo 200 > "$TMP/code"
cat > "$TMP/collector.py" <<'EOF'
import http.server, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        code = int(open(sys.argv[2]).read())
        if code == 200:
            open(sys.argv[1], "ab").write(self.path.encode() + b" " + body + b"\n")
        self.send_response(code); self.end_headers()
    def log_message(self, *a): pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(sys.argv[3], "w").write(str(s.server_port)); s.serve_forever()
EOF
python3 "$TMP/collector.py" "$GOT" "$TMP/code" "$TMP/port" & COLLECTOR=$!
trap 'kill "$COLLECTOR" 2>/dev/null; rm -rf "$TMP"' EXIT
for _ in $(seq 1 50); do [ -s "$TMP/port" ] && break; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$TMP/port")"
otel() { TEAMWRIGHT_OTLP_ENDPOINT="$URL" python3 scripts/tw-otel "$@" > "$TMP/out" 2>&1; }
# sel EVENT EXPR: EXPR over the flat attribute dicts `e` of that event
sel() { python3 - "$GOT" "$1" "$2" <<'EOF'
import json, sys
got = []
for line in open(sys.argv[1]):
    for rl in json.loads(line.split(" ", 1)[1])["resourceLogs"]:
        for r in rl["scopeLogs"][0]["logRecords"]:
            d = {a["key"]: list(a["value"].values())[0] for a in r["attributes"] + rl["resource"]["attributes"]}
            got.append(d)
e = [d for d in got if d["event.name"] == "teamwright." + sys.argv[2]]
print(eval(sys.argv[3]))
EOF
}

# ---- journal lines from the hooks themselves ---------------------------------------------
export CLAUDE_PROJECT_DIR="$P"
hook_json Write s1 "file_path=$P/.teamwright/config.yml" "content=mode: gate-first" @agent_id=a-1 @agent_type=developer | bash scripts/hooks/review-gate.sh > /dev/null
hook_json Bash s1 "command=cat .env.production" @agent_id=a-1 @agent_type=developer | bash scripts/hooks/sensitive-guard.sh > /dev/null
expect_rc "the journal's gate line names the task" T-7 "$(python3 -c "import json; print(json.loads(open('.teamwright/logs/gates.jsonl').readline())['task'])")"
stop() {  # stop OUTPUT_TOKENS [STAGE]
  python3 - "$1" "${2:-}" <<'EOF' >> .teamwright/logs/outcomes.jsonl
import json, sys, time
print(json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "event": "SubagentStop" if not sys.argv[2] else "Stop",
                  "session_id": "s1", "agent_id": "" if sys.argv[2] else "a-1", "agent_type": "" if sys.argv[2] else "developer",
                  "outcome": "escalate" if sys.argv[2] else "none", "stage": sys.argv[2], "current_task": "T-7", "tool_calls": 3,
                  "batch_reason": "secret-batch-words", "tokens": {} if sys.argv[2] else
                  {"claude-sonnet-5-5": {"input": 0, "output": int(sys.argv[1]), "cache_read": 0, "cache_write": 0}}}))
EOF
}
stop 1000; stop 0 implement

python3 scripts/tw-otel export > "$TMP/out" 2>&1; expect_rc "off without an endpoint" "0 0" "$? $(wc -c < "$GOT" | tr -d ' ')"
otel export; expect_rc "export delivers" 0 "$?"
expect_rc "to the OTLP logs path" /v1/logs "$(cut -d' ' -f1 "$GOT" | sort -u)"
expect_rc "a gate event carries task, role, stage and area" "T-7 developer implement api" \
  "$(sel gate "' '.join(e[0][k] for k in ('tw.task', 'tw.role', 'tw.stage', 'tw.area'))")"
expect_rc "and the gate, the decision, the session" "state-guard deny s1 Write" \
  "$(sel gate "' '.join(e[0][k] for k in ('tw.gate', 'tw.decision', 'session.id', 'tool_name'))")"
expect_rc "a reason code made of the kit's words" True "$(sel gate "all(d['tw.reason_code'] != 'other' for d in e) and len(e) == 2")"
expect_rc "usage per role with a cost at list prices" "developer 1000 0.01" "$(sel usage "' '.join(str(e[0][k]) for k in ('tw.role', 'output_tokens', 'cost_usd_est'))")"
expect_rc "an escalation is an outcome event" 1 "$(sel outcome "sum(d['tw.outcome'] == 'escalate' for d in e)")"
expect_rc "the resource names the service and the kit version" "teamwright 9.9.9" "$(sel gate "e[0]['service.name'] + ' ' + e[0]['tw.kit_version']")"
grep -qE "secret-module|secret-batch-words|env.production|config\.yml|$P" "$GOT" \
  && bad "no path, command or task text in what was sent" || ok "no path, command or task text in what was sent"

# ---- only what is new; nothing lost ----------------------------------------------------------
before="$(wc -l < "$GOT")"; otel export; expect_rc "nothing new: nothing sent" "$before" "$(wc -l < "$GOT")"
stop 1500; echo 503 > "$TMP/code"; otel export; expect_rc "collector down: exit 1" 1 "$?"
echo 200 > "$TMP/code"; otel export
expect_rc "sent with the next export, as the use since the last one" "1000 500" "$(sel usage "' '.join(str(d['output_tokens']) for d in e)")"
printf '{"ts": "2020-01-01T00:00:00Z", "event": "gate", "gate": "old-gate", "decision": "deny", "reason": "x"}\n' >> .teamwright/logs/gates.jsonl
otel export; expect_rc "a line older than a day is not sent" 0 "$(sel gate "sum(d['tw.gate'] == 'old-gate' for d in e)")"
stop 1600; echo 400 > "$TMP/code"; otel export; echo 200 > "$TMP/code"; stop 1700; otel export
expect_rc "a batch the backend refuses for good does not block the next" 100 "$(sel usage "e[-1]['output_tokens']")"

# ---- opt-in, credentials, the hook ----------------------------------------------------------------
hook_json Bash s2 "command=cat .env.production" | bash scripts/hooks/sensitive-guard.sh > /dev/null
TEAMWRIGHT_OTLP_REASONS=1 otel export; expect_rc "the text of a refusal only with the opt-in" "True False" \
  "$(sel gate "'tw.reason' in e[-1], 'tw.reason' in e[0]" | tr -d '(),')"
TEAMWRIGHT_OTLP_ENDPOINT=http://collector.example.com TEAMWRIGHT_OTLP_HEADERS="Authorization=Bearer%20x" python3 scripts/tw-otel export > "$TMP/out" 2>&1
expect_rc "a credential over plain http to another machine is refused" 2 "$?"
n="$(wc -l < "$GOT")"
hook_json Bash s3 "command=cat .env.production" | bash scripts/hooks/sensitive-guard.sh > /dev/null
printf '{"hook_event_name": "Stop", "session_id": "s3", "cwd": "%s", "last_assistant_message": "Outcome: barrier"}' "$P" \
  | TEAMWRIGHT_OTLP_ENDPOINT="$URL" bash scripts/hooks/journal.sh > "$TMP/out"
expect_rc "the journal hook prints nothing" 0 "$(wc -c < "$TMP/out" | tr -d ' ')"
for _ in $(seq 1 60); do [ "$(wc -l < "$GOT")" -gt "$n" ] && break; sleep 0.1; done
expect_rc "a stop exports in the background" 1 "$(sel outcome "sum(d['session.id'] == 's3' for d in e)")"

# ---- attributes for Claude Code's own telemetry -------------------------------------------------------
expect_rc "attrs: task, stage, area, after what is already set" "team=x,tw.task=T-7,tw.stage=review,tw.area=api" \
  "$(OTEL_RESOURCE_ATTRIBUTES=team=x python3 scripts/tw-otel attrs --task T-7 --stage review)"
python3 scripts/tw-otel attrs --task 'T-7,x=y' > /dev/null 2>&1; expect_rc "attrs: not a task id is refused" 2 "$?"

# ---- the example dashboard asks for attributes that exist ------------------------------------------------
python3 - "$KIT/examples/grafana-teamwright.json" "$KIT/template/scripts/tw-otel" > "$TMP/out" 2>&1 <<'EOF'
import json, re, sys
d, src = json.load(open(sys.argv[1])), open(sys.argv[2]).read()
names = {m.replace(".", "_") for m in re.findall(r"[\"'\s(]((?:tw|event|service|session)\.[a-z_]+|cost_usd_est|output_tokens)\b", src)}
used = set()
for p in d["panels"]:
    for t in p["targets"]:
        used |= set(re.findall(r"\b(tw_[a-z_]+|event_name|service_name|cost_usd_est|output_tokens)\b", t["expr"] + t["legendFormat"]))
print("missing", sorted(used - names), len(d["panels"]))
EOF
expect_rc "the dashboard uses only exported attributes" "missing [] 6" "$(cat "$TMP/out")"

finish
