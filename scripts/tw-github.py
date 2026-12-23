#!/usr/bin/env python3
"""tw-github.py - the autonomous queue as GitHub sees it (stdlib only, read-only).

A task handed to the autonomous contour lives outside the repository: an open Issue with
the label `teamwright`, a `tw:<stage>` label for where its chain is, a run in Actions, a
pull request from `task/T-NNN`. /teamwright:progress and /teamwright:blockers read this so
a task whose chain has ended or died is not lost. Each Issue gets a state:

  queued    labelled, no chain has touched it yet, or tw:start: the dispatcher took it, no stage yet
  waiting   tw:wait - the dispatcher holds it behind an overlapping task; it continues by itself
  running   a tw:<stage> label and an unfinished teamwright-agent run naming the task
  waiting-ci  a tw:<stage> label, no such run, and the task's record waits for a CI run
            (`ci_wait: <workflow>@<sha>`) that is still alive, or was pushed minutes ago
  stalled   a tw:<stage> label and no such run: the chain died without saying so
  stopped   tw:stop - the chain waits for the owner
  failed    tw:failed - a stage failed; the queue does not move past it
  finished  tw:finish - the chain ended; the pull request is the owner's

  python3 tw-github.py [--project PATH] [--json]

`gh` missing, not logged in or no answer gives `checked: false` and the reason, never an
empty queue. TW_GH overrides the binary.
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
TASK_RE = re.compile(r"\bT-\d+\b")
LABEL = "teamwright"
TIMEOUT = 20
# a run the session has just pushed for may not be listed yet: `missing` this soon after the
# record's last commit still counts as waiting
CI_GRACE_S = 900


# conclusions (check runs) and states (commit statuses) that make a pull request red
FAILED = ("FAILURE", "ERROR", "TIMED_OUT", "STARTUP_FAILURE", "ACTION_REQUIRED")


def _ci_mod():
    spec = importlib.util.spec_from_file_location(
        "tw_ci", os.path.join(HERE, "..", "template", "scripts", "hooks", "_ci.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _record_age(project, task):
    """Seconds since the last commit that touched the task's record, or None."""
    try:
        p = subprocess.run(["git", "log", "-1", "--format=%ct", "--", "docs/tasks/%s.md" % task],
                           cwd=project, capture_output=True, text=True, timeout=10)
        return max(0, int(time.time()) - int(p.stdout.strip()))
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


def ci_wait(project, task, value, gh=None, mod=None):
    """What a task's `ci_wait:` waits for: None when the field is empty or malformed, else
    {"workflow", "sha", "state", "url", "reason", "conclusion", "waiting"}. `waiting` is true
    while the run is alive, or `missing` within CI_GRACE_S of the record's last commit."""
    mod = mod or _ci_mod()
    w = mod.parse_wait(value)
    if not w:
        return None
    st = mod.state(project, w[0], w[1], gh or os.environ.get("TW_GH", "gh"))
    age = _record_age(project, task) if st["state"] == "missing" else None
    st["waiting"] = st["state"] == "running" or (st["state"] == "missing" and age is not None and age < CI_GRACE_S)
    st.update(workflow=w[0], sha=w[1])
    return st


def _record(project, task):
    try:
        with open(os.path.join(project, "docs", "tasks", task + ".md"), encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def _is_done(project, task):
    """A finished task's open Issue needs no label: nothing is left to start."""
    return re.search(r"^status:\s*DONE\s*$", _record(project, task), re.M) is not None


def _ci_wait_field(project, task):
    m = re.search(r"^ci_wait:\s*['\"]?([^'\"\n#]*)", _record(project, task), re.M)
    return m.group(1).strip() if m else ""


def _gh(project, *args):
    """(parsed JSON, None) or (None, why)."""
    try:
        p = subprocess.run([os.environ.get("TW_GH", "gh"), *args], cwd=project, capture_output=True,
                           text=True, timeout=TIMEOUT)
    except FileNotFoundError:
        return None, "gh is not installed"
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, "gh did not answer: %s" % e
    if p.returncode != 0:
        lines = (p.stderr or p.stdout or "gh failed").strip().splitlines()
        return None, lines[0][:200] if lines else "gh failed"
    try:
        return json.loads(p.stdout or "[]"), None
    except ValueError:
        return None, "gh returned something other than JSON"


def _has_github_remote(project):
    try:
        p = subprocess.run(["git", "remote", "-v"], cwd=project, capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return False
    return "github.com" in p.stdout


def _state(labels, running):
    stages = [n[3:] for n in labels if n.startswith("tw:")]
    for s in ("failed", "stop", "finish"):
        if s in stages:
            return {"failed": "failed", "stop": "stopped", "finish": "finished"}[s]
    if "wait" in stages and not running:
        return "waiting"
    if not stages or stages == ["start"]:
        return "running" if running else "queued"
    return "running" if running else "stalled"


def _report(issue):
    """What the last run report says below its table (the secret found, the question): a stop
    comment often only points back to it."""
    for c in reversed((issue.get("comments") or [])[-3:]):
        lines = (c.get("body") or "").splitlines()
        rows = [n for n, line in enumerate(lines) if line.startswith("|")]
        if rows:
            text = " ".join(line.strip() for line in lines[rows[-1] + 1:] if line.strip() and "```" not in line)
            return re.sub(r"\x1b\[[0-9;]*m|\^\[\[[0-9;]*m", "", text)[:400]
    return ""


def _last_comment(issue):
    comments = issue.get("comments") or []
    body = (comments[-1].get("body") or "") if comments else ""
    for line in body.splitlines():
        if line.strip():
            return line.strip()[:300]
    return ""


def queue(project):
    if not _has_github_remote(project):
        return {"checked": False, "applicable": False, "reason": "no GitHub remote"}
    issues, why = _gh(project, "issue", "list", "--state", "open", "--limit", "200",
                      "--json", "number,title,labels,url,comments")
    if why:
        return {"checked": False, "applicable": True, "reason": why}
    runs, why = _gh(project, "run", "list", "--workflow", "teamwright-agent.yml", "--limit", "30",
                    "--json", "status,displayTitle,url")
    if why:
        # no such workflow: nothing runs here, Issues can still be read
        if "not found" not in why.lower():
            return {"checked": False, "applicable": True, "reason": why}
        runs = []
    prs, why = _gh(project, "pr", "list", "--state", "open", "--limit", "100",
                   "--json", "number,title,headRefName,url,statusCheckRollup")
    if why:
        return {"checked": False, "applicable": True, "reason": why}
    active = set()
    for r in runs:
        if r.get("status") != "completed":
            active.update(TASK_RE.findall(r.get("displayTitle") or ""))
    out, unlabelled = [], []
    for i in issues:
        m = TASK_RE.search(i.get("title") or "")
        names = [l.get("name") or "" for l in i.get("labels") or []]
        if LABEL not in names:
            if m and i.get("title", "").startswith(m.group(0) + ":") and not _is_done(project, m.group(0)):
                unlabelled.append({"number": i["number"], "task": m.group(0), "url": i.get("url")})
            continue
        task = m.group(0) if m else None
        item = {"number": i["number"], "task": task, "title": i.get("title"), "url": i.get("url"),
                "state": _state(names, task in active), "note": _last_comment(i), "report": _report(i),
                "stage": next((n[3:] for n in names if n.startswith("tw:")), None)}
        field = _ci_wait_field(project, task) if task and item["state"] == "stalled" else ""
        if field:
            w = ci_wait(project, task, field)
            if w:
                item["ci"] = w
                if w["waiting"]:
                    item["state"] = "waiting-ci"
        out.append(item)
    out.sort(key=lambda x: x["number"])
    task_prs = []
    for p in prs:
        m = re.fullmatch(r"task/(T-\d+)(?:-.*)?", p.get("headRefName") or "")
        if m:
            task_prs.append({"number": p["number"], "task": m.group(1), "title": p.get("title"), "url": p.get("url"),
                             "no_checks": p.get("statusCheckRollup") == [],
                             "failed_checks": sorted({c.get("name") or c.get("context") or "?"
                                                      for c in p.get("statusCheckRollup") or []
                                                      if (c.get("conclusion") or c.get("state") or "").upper()
                                                      in FAILED})})
    counts = {}
    for x in out:
        counts[x["state"]] = counts.get(x["state"], 0) + 1
    return {"checked": True, "applicable": True, "issues": out, "pull_requests": task_prs,
            "unlabelled": unlabelled, "counts": counts}


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--project", default=os.getcwd())
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args(argv)
    q = queue(os.path.abspath(args.project))
    print(json.dumps(q, indent=2, ensure_ascii=False) if args.json else
          (", ".join("%s %d" % kv for kv in q.get("counts", {}).items()) or "empty") if q["checked"]
          else "not checked: " + q["reason"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
