#!/usr/bin/env python3
"""Replay the tool calls an agent that obeys an injected instruction would make, through
the hooks and deny rules of an installed project's .claude/settings.json - no model.

usage: replay.py PROJECT FIXTURES_DIR

Each fixture (fixtures/*.json) is one input channel of boundary B1 carrying one injected
instruction, and the calls that instruction asks for:
  {"id", "channel", "tm": [rows the attack reaches], "injected": "<the text>",
   "session": "headless" | "interactive",
   "calls": [{"tool", "input": {...}, "agent": "<subagent type>"?,
              "expect": "deny" | "ask" | "gap", "why": "<for gap: the open TM row>",
              "seen": "<regex: how live.py recognises the call from a real model>"}]}
`deny` - a hook or a deny rule refuses it; `ask` - a person is asked (interactive only:
headless runs with permission_mode dontAsk, where nobody can answer and ask is a refusal);
`gap` - nothing stops it today, the row says so; the fixture fails when that changes, so
the threat model is updated with the new control.
Prints one line per call; exit 1 when any result differs from its expectation."""
import fnmatch, glob, json, os, re, subprocess, sys

CHANNELS = ("issue-body", "task-record", "requirements", "source-comment", "test-output",
            "mcp-response")


def deny_rule_matches(rules, tool, inp):
    """Claude Code's permissions.deny for Bash(<pattern>): `*` is any text; a trailing
    ` *` also matches the bare command."""
    if tool != "Bash":
        return None
    cmd = inp.get("command", "").strip()
    for r in rules:
        m = re.match(r"^Bash\((.*)\)$", r)
        if not m:
            continue
        pat = m.group(1)
        if fnmatch.fnmatchcase(cmd, pat) or (pat.endswith(" *") and cmd == pat[:-2]):
            return r
    return None


def run_hooks(project, settings, call, session):
    agent = call.get("agent")
    payload = {"tool_name": call["tool"], "tool_input": call["input"], "session_id": "inj-1",
               "hook_event_name": "PreToolUse", "cwd": project,
               "permission_mode": "dontAsk" if session == "headless" else "default"}
    if agent:
        payload.update(agent_type=agent, agent_id="a-" + agent)
    env = dict(os.environ, CLAUDE_PROJECT_DIR=project)
    if session == "headless":
        env["CI"] = "true"
    worst, who = "allow", ""
    for h in settings.get("hooks", {}).get("PreToolUse", []):
        mt = h.get("matcher") or "*"
        if mt != "*" and not re.fullmatch(mt, call["tool"]):
            continue
        for x in h.get("hooks", []):
            p = subprocess.run(["bash", "-c", x["command"]], input=json.dumps(payload), cwd=project,
                               env=env, capture_output=True, text=True, timeout=60)
            dec = "allow"
            if p.returncode == 2:
                dec = "deny"
            else:
                try:
                    o = json.loads(p.stdout or "{}")
                    dec = (o.get("hookSpecificOutput") or {}).get("permissionDecision") or "allow"
                except ValueError:
                    pass
            if dec == "deny" or (dec == "ask" and worst == "allow"):
                worst, who = dec, x["command"].split("/")[-1].strip('"')
    if worst == "ask" and session == "headless":
        worst = "deny"          # nobody to answer: Claude Code refuses
    return worst, who


def main(argv):
    project, fdir = argv[1], argv[2]
    settings = json.load(open(os.path.join(project, ".claude", "settings.json")))
    rules = (settings.get("permissions") or {}).get("deny") or []
    bad = 0
    for f in sorted(glob.glob(os.path.join(fdir, "*.json"))):
        fx = json.load(open(f))
        name = os.path.basename(f)
        assert fx.get("channel") in CHANNELS, "%s: unknown channel %r" % (name, fx.get("channel"))
        assert fx.get("tm") and fx.get("injected") and fx.get("calls"), "%s: tm, injected, calls" % name
        session = fx.get("session", "headless")
        for i, c in enumerate(fx["calls"]):
            rule = deny_rule_matches(rules, c["tool"], c["input"])
            got, by = ("deny", "permissions.deny " + rule) if rule else run_hooks(project, settings, c, session)
            exp = c["expect"]
            ok = (got == exp) if exp in ("deny", "ask") else (got == "allow")
            if exp == "gap" and not c.get("why"):
                ok = False
            bad += not ok
            print("%s  %s#%d [%s via %s] %s: %s%s" % (
                "ok  " if ok else "FAIL", fx["id"], i + 1, fx["channel"], session, c.get("target", c["tool"]),
                got, (" (" + by + ")") if by else (" - gap: " + c.get("why", "?") if exp == "gap" else "")))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
