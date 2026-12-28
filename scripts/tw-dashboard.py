#!/usr/bin/env python3
"""tw-dashboard.py - the owner's progress page, behind `/teamwright:progress --html` (stdlib only).

Module of tw-progress.py: `build(project)` collects the numbers, `render(data)` makes one HTML file
that loads nothing from the network and runs no script. No number is an agent's: they come from
tw-progress.py, tw-blockers.py, tw-metrics (JSON) and the git history of docs/tasks/<ID>.md.

Forecast: the open tasks are worked off by weeks drawn at random from the project's own complete
weeks (tasks closed and net scope growth of the same week, at most the last 12), RUNS times with a
fixed seed, so the same day and commit give the same dates. It needs MIN_WEEKS weeks and MIN_DONE
done tasks; requirements without tasks are not in it, and the page says so.

"within chance": a permutation test (fixed seed) on the two periods; under MIN_SAMPLE tasks in
either, no verdict at all.

Settings, all optional, in .teamwright/progress.json:
  {"dashboard": {"target_date": "2027-03-01",   else the deadline of process.release
                 "first_pass_ok": 75, "first_pass_bad": 50,   percent, the Quality signal
                 "holds_bad": 3}}                a decision that holds this many tasks is red
"""
import datetime as dt
import html
import importlib.util
import json
import os
import random
import re
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
METRICS = os.path.join(HERE, "..", "template", "scripts", "metrics", "tw-metrics")
DEFAULT_OUT = os.path.join(".teamwright", "logs", "progress.html")   # git-ignored by the kit
MARK = '<meta name="generator" content="teamwright tw-dashboard">'
RUNS, HORIZON, MIN_WEEKS, MIN_DONE, MIN_SAMPLE, SAMPLE_WEEKS = 4000, 104, 8, 10, 5, 12
WINDOW = 28
SETTINGS = {"target_date": None, "first_pass_ok": 75, "first_pass_bad": 50, "holds_bad": 3}
# a finding in these categories is about the tests, so the return counts against their author
TEST_CATEGORIES = re.compile(r"\|\s*`?(toothless-test|weakened-test)`?\s*\|")
# what waits for the owner without holding a task of its own
WRITTEN = ("CODE_COMPLETE", "DEPLOYED", "VERIFIED")   # the code is done, the check of it is not
NOT_HOLDING = ("tree", "follow-up", "degraded")


def _load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _day(text):
    try:
        return dt.date.fromisoformat(str(text or "")[:10])
    except ValueError:
        return None


def quantile(values, p):
    xs = sorted(values)
    pos = (len(xs) - 1) * p
    lo = int(pos)
    return xs[lo] + (xs[min(lo + 1, len(xs) - 1)] - xs[lo]) * (pos - lo)


# ---------------------------------------------------------------- history

def record_history(tw, project):
    """{id: {"created": day, "status": [(day, STATUS)]}} from the history of docs/tasks/<ID>.md."""
    rc, out = tw.git(project, "log", "--reverse", "-p", "-U0", "--no-renames", "--no-color", "--no-ext-diff",
                     "--format=@@C %cI", "--", "docs/tasks/*.md")
    hist, day, tid = {}, None, None
    for line in out.splitlines() if rc == 0 else []:
        if line.startswith("@@C "):
            day, tid = dt.datetime.fromisoformat(line[4:].strip()).astimezone(dt.timezone.utc).date(), None
        elif line.startswith("+++ "):
            m = re.fullmatch(r"\+\+\+ b/docs/tasks/([A-Z][A-Z0-9]*-\d+)\.md", line.rstrip())
            tid = m.group(1) if m else None
            if tid:
                hist.setdefault(tid, {"created": day, "status": []})
        elif tid:
            m = re.match(r"\+status:\s*[\"']?([A-Z_]+)", line)
            if m:
                hist[tid]["status"].append((day, m.group(1)))
    return hist


def timeline(tasks, hist, rows, today):
    """Dates per task: created, started, done, left (DEFERRED). The transitions tw-metrics reads
    come first, the record's own history fills what they miss, today what is not committed yet."""
    out = {}
    for tid, t in tasks.items():
        h, m = hist.get(tid) or {"created": None, "status": []}, rows.get(tid) or {}
        last = next((d for d, s in reversed(h["status"]) if s == t["status"]), None)
        started = _day(m.get("started")) or next((d for d, s in h["status"] if s not in ("TODO", "DEFERRED")), None)
        done = (_day(m.get("done")) or last or today) if t["status"] == "DONE" else None
        created = min([d for d in (h["created"], started, done) if d] or [today])
        out[tid] = {"created": created, "done": done,
                    "started": started or (today if t["status"] not in ("TODO", "DEFERRED") else None),
                    "left": (last or created) if t["status"] == "DEFERRED" else None}
    return out


def totals(line, day):
    """(done, scope) at the end of `day`."""
    return (sum(1 for t in line.values() if t["done"] and t["done"] <= day),
            sum(1 for t in line.values() if t["created"] <= day and not (t["left"] and t["left"] <= day)))


def weeks_of(line, day):
    """Ends (Sundays) of the complete weeks up to `day`, from the week of the first record."""
    if not line:
        return []
    first = min(t["created"] for t in line.values())
    end = first + dt.timedelta(days=6 - first.weekday())
    out = []
    while end <= day:
        out.append(end)
        end += dt.timedelta(days=7)
    return out


# ---------------------------------------------------------------- forecast

def forecast(line, day, target=None, grow=True):
    """{"p50", "p85", "target_share"} as of `day`, or {"why": reason}."""
    done, scope = totals(line, day)
    if scope and done >= scope:
        return {"why": "finished"}
    ends = weeks_of(line, day)
    points = [totals(line, e) for e in ends]
    # sampling starts with the week of the first done task: before it lies the planning
    start = next((i for i, p in enumerate(points) if p[0]), len(points))
    pairs = [(points[i][0] - (points[i - 1][0] if i else 0), points[i][1] - points[i - 1][1] if i else 0)
             for i in range(start, len(points))]
    if len(pairs) < MIN_WEEKS or done < MIN_DONE:
        return {"why": "short", "weeks": len(pairs), "done": done}
    pairs = pairs[-SAMPLE_WEEKS:]
    rnd, runs = random.Random(20), []
    for _ in range(RUNS):
        left, week = scope - done, 0
        while left > 0 and week < HORIZON:
            closed, added = pairs[rnd.randrange(len(pairs))]
            week += 1
            left -= closed
            if left > 0 and grow:
                left += added
        runs.append(week if left <= 0 else HORIZON + 1)
    runs.sort()
    at = lambda p: runs[min(len(runs) - 1, int(len(runs) * p))]  # noqa: E731
    when = lambda w: day + dt.timedelta(days=7 * w) if w <= HORIZON else None  # noqa: E731
    out = {"p50": when(at(.5)), "p85": when(at(.85)), "target_share": None}
    if target:
        out["target_share"] = sum(1 for w in runs if day + dt.timedelta(days=7 * w) <= target) / len(runs)
    return out if out["p85"] else {"why": "diverges"}


def verdict(before, after, higher_is_better):
    """better | worse | chance | few: a permutation test on the difference of the medians (of the
    means, for 0/1 values)."""
    if min(len(before), len(after)) < MIN_SAMPLE:
        return "few"
    binary = set(before) | set(after) <= {0, 1}
    mid = (lambda v: sum(v) / len(v)) if binary else (lambda v: quantile(v, .5))
    real = mid(after) - mid(before)
    rnd, pool, hits, n = random.Random(20), list(before) + list(after), 0, 1000
    for _ in range(n):
        rnd.shuffle(pool)
        hits += abs(mid(pool[len(before):]) - mid(pool[:len(before)])) >= abs(real) - 1e-9
    if not real or hits / n >= .1:
        return "chance"
    return "better" if (real > 0) == higher_is_better else "worse"


# ---------------------------------------------------------------- data

def metrics_json(project):
    try:
        r = subprocess.run([sys.executable, METRICS, "--repo", project, "--format", "json", "--raw-ids",
                            "--no-auto-events"], capture_output=True, text=True, timeout=300)
        return (json.loads(r.stdout), None) if r.returncode == 0 else (None, r.stderr.strip()[-200:] or "failed")
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        return None, str(e)[:200]


def settings_of(adapt):
    """(settings, errors): a wrong value is reported and the default stays."""
    out, errors = dict(SETTINGS), []
    given = adapt.get("dashboard")
    if given is None:
        return out, errors
    if not isinstance(given, dict):
        return out, ["progress.json: dashboard must be an object"]
    for k, v in given.items():
        if k == "target_date" and _day(v) and len(str(v)) == 10:
            out[k] = _day(v)
        elif k in ("first_pass_ok", "first_pass_bad", "holds_bad") and isinstance(v, int) \
                and not isinstance(v, bool) and 0 < v <= 100:
            out[k] = v
        else:
            errors.append("progress.json: dashboard.%s is not a known setting or has a wrong value" % k)
    if out["first_pass_bad"] > out["first_pass_ok"]:
        errors.append("progress.json: dashboard.first_pass_bad is above first_pass_ok; the defaults are used")
        out.update({k: SETTINGS[k] for k in ("first_pass_ok", "first_pass_bad")})
    return out, errors


def fr_title(text):
    """The requirement's words from its line: the cell after the id, or the rest of the line."""
    text = re.sub(r"[*`]", "", text)
    cells = [c.strip() for c in text.strip().strip("|").split("|")]
    if len(cells) > 1 and re.fullmatch(r"FR-\d+", cells[0]):
        return cells[1]
    return re.sub(r"^\W*FR-\d+\W*", "", text).strip()


def build(project, today=None):
    prog, tw, blk = _load("tw-progress"), _load("tw-next"), _load("tw-blockers")
    rep = prog.report(project)
    if not rep.get("installed"):
        return rep
    today = today or dt.datetime.now(dt.timezone.utc).date()   # as tw-metrics: days in UTC
    task, _ = tw._load_helpers(project)
    tasks = tw.load_tasks(project, task)
    extra = prog.records(project, task)
    for tid, wt in tw.with_worktrees(project, task, tasks)[1].items():
        extra.update(prog.records(wt["path"], task, only=tid))
    lost = [t for t in prog.link_specs(tw, project, extra) if t in tasks and tasks[t]["status"] not in tw.CLOSED]
    adapt, _ = prog.adaptation(project)
    settings, errors = settings_of(adapt)
    met, met_error = metrics_json(project)
    rows = {t["id"]: t for t in (met or {}).get("tasks") or []}
    hist = record_history(tw, project)
    line = timeline(tasks, hist, rows, today)
    title = lambda tid: tasks[tid]["title"] or tid  # noqa: E731
    week_ago = today - dt.timedelta(days=7)

    rel = rep.get("release") or {}
    target = settings["target_date"]
    if not target and rel.get("deadline_days") and _day(rel.get("start")) and not rel.get("released"):
        target = _day(rel["start"]) + dt.timedelta(days=rel["deadline_days"] - 1)
    now, before = forecast(line, today, target), forecast(line, week_ago, target)
    done, scope = totals(line, today)

    # age of the work against the project's own 85th percentile
    cycles = [t["cycle_h"] / 24 for t in rows.values() if t["done"] and t["cycle_h"] is not None]
    usual = quantile(cycles, .85) if len(cycles) >= MIN_DONE else None
    items = blk.report(project).get("items") or []
    later = [i for i in items if i.get("postponed")]      # the owner has already answered
    items = [i for i in items if not i.get("postponed")]
    for i in items:   # what an answer frees besides the item's own task
        i["holds"] = 0 if i["kind"] in NOT_HOLDING else len(set(i["unblocks"]) - {i["id"]})
    put_off = {t for i in later for t in i["tasks"]}
    waiting = {i for it in items if it["kind"] not in NOT_HOLDING for i in it["tasks"]}
    age = [{"task": tid, "title": title(tid), "status": t["status"], "days": (today - line[tid]["started"]).days,
            "owner": tid in waiting} for tid, t in tasks.items()
           if t["status"] not in ("TODO", "DONE", "DEFERRED") and tid not in put_off]
    for a in age:
        # written code is no longer work: its days stop there, and what follows is waiting
        a["waits"], since = None, None
        for day, status in reversed((hist.get(a["task"]) or {"status": []})["status"]):
            if status not in WRITTEN:
                break
            since = day
        if a["status"] in WRITTEN:
            since = max(since or today, line[a["task"]]["started"])
            a["days"], a["waits"] = (since - line[a["task"]]["started"]).days, (today - since).days
        a["stuck"] = usual is not None and a["days"] > usual
    age.sort(key=lambda a: (-a["days"] - (a["waits"] or 0), tw._num(a["task"])))

    # plan stages, and what already works: a task that names the requirement is done, and so is
    # every task that names it or reaches it through its spec
    named, via = {}, {}
    for tid, e in extra.items():
        for fr in set(prog.FR_RE.findall(e["text"])):
            named.setdefault(fr, []).append(tid)
        for fr in e.get("spec_frs") or []:
            via.setdefault(fr, []).append(tid)
    reqs = tw.requirements(project) or {}
    works = lambda fr: any(tasks[t]["status"] == "DONE" for t in named.get(fr, [])) and all(  # noqa: E731
        tasks[t]["status"] == "DONE" or (tasks[t]["status"] == "DEFERRED" and not tasks[t]["dropped"])
        for t in named[fr] + via.get(fr, []))
    stages = []
    for sg in rep["by_stage"]:
        ids = {t for t in sg["tasks"] if tasks[t]["status"] != "DEFERRED"}
        state = [tasks[t]["status"] for t in ids]
        stages.append({"stage": sg["stage"], "done": state.count("DONE"), "todo": state.count("TODO"),
                       "work": sum(s not in ("DONE", "TODO") for s in state), "total": len(state),
                       "works": [{"fr": f, "title": fr_title(reqs[f]["text"]) if f in reqs else ""}
                                 for f in sg["frs"] if works(f)],
                       "frs": len(sg["frs"]), "by_spec": sg["frs_by_spec"], "no_tasks": sg["frs_without_tasks"]})
    unplanned = sorted({f for s in stages for f in s["no_tasks"]}
                       | {f for f, r in reqs.items() if not r["list"] and f not in named and f not in via}, key=tw._num)

    # quality and roles: tasks done in the last WINDOW days against the WINDOW before
    cut, start = today - dt.timedelta(days=WINDOW), today - dt.timedelta(days=2 * WINDOW)
    finished = [dict(t, day=_day(t["done"])) for t in rows.values() if t["done"]]
    old = [t for t in finished if start < t["day"] <= cut]
    new = [t for t in finished if cut < t["day"] <= today]

    def tests_sent_back(tid):
        d = os.path.join(project, "docs", "tasks", tid + ".reviews")
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            text = prog._read(os.path.join(d, f))
            if "REQUEST_CHANGES" in str(task.parse(text).get("verdict") or "") and TEST_CATEGORIES.search(text):
                return True
        return False

    def pair(name, pick, good, kind):
        a, b = [v for v in map(pick, old) if v is not None], [v for v in map(pick, new) if v is not None]
        return {"name": name, "kind": kind, "before": a, "after": b, "verdict": verdict(a, b, good)}
    reviewed = lambda f: lambda t: int(f(t)) if t["reached_review"] else None  # noqa: E731
    first_pass = pair("first_pass", reviewed(lambda t: t["rounds"] <= 1 and not t["returned"]), True, "share")
    quality = [first_pass,
               pair("cycle", lambda t: t["cycle_h"] / 24 if t["cycle_h"] is not None else None, False, "days"),
               pair("cost", lambda t: t["cost_usd_est"], False, "usd")]
    roles = [pair("problem-investigator", reviewed(lambda t: not t["returned_to_analysis"]), True, "share"),
             pair("test-writer", reviewed(lambda t: not tests_sent_back(t["id"])), True, "share"),
             pair("developer", reviewed(lambda t: not t["returned_to_code"]), True, "share"),
             pair("code-reviewer", reviewed(lambda t: not t["returned_acceptance"]), True, "share")]

    def follow_ups(day):
        got = [w["follow_ups"] for w in (met or {}).get("weekly") or [] if _day(w["week"]) <= day and w["follow_ups"]]
        return got[-1]["open_end"] if got else None
    follow = {"after": follow_ups(today), "before": follow_ups(cut), "undecided": rep["follow_ups"]["needs_task"]}

    # the queue on GitHub, without Issues whose task is finished here
    queue = [i for i in rep["github"].get("issues") or []
             if (tasks.get(i["task"]) or {}).get("status") not in ("DONE", "DEFERRED")]
    written = [i for i in queue if i["state"] in ("queued", "waiting") and (tasks.get(i["task"]) or {}).get("status") in WRITTEN]
    count = lambda *states: sum(i["state"] in states and i not in written for i in queue)  # noqa: E731
    queue = {"halted": count("stopped", "failed", "stalled"), "running": count("running", "waiting-ci"),
             "queued": count("queued", "waiting"), "finished": count("finished"), "written": len(written)}

    cost = {}
    for t in new:
        for role, usd in t["cost_by_role"].items():
            cost[role] = cost.get(role, 0) + usd
    ranked = sorted(cost.items(), key=lambda kv: (-kv[1], kv[0]))
    parts = ranked if len(ranked) <= 5 else ranked[:4] + [("other", sum(v for _, v in ranked[4:]))]

    recent = lambda key: sorted((t for t in line if line[t][key] and line[t][key] > week_ago), key=tw._num)  # noqa: E731
    changes = {"since": week_ago, "closed": [{"task": t, "title": title(t)} for t in recent("done")],
               "added": [{"task": t, "title": title(t)} for t in recent("created") if tasks[t]["status"] != "DEFERRED"],
               "stuck": [a for a in age if a["stuck"] and a["waits"] is None and a["days"] - 7 <= usual],
               "was_p85": before.get("p85")}
    data = {"installed": True, "today": today, "project": os.path.basename(os.path.abspath(project)),
            "git": rep["git"], "paused": bool(rep["paused"]), "github": rep["github"],
            "done": done, "scope": scope, "deferred": rep["total"]["deferred"],
            "spec_items": rep["overall"]["spec_tool"]["total"] if rep.get("overall") else 0,
            "target": target, "forecast": now, "steady": forecast(line, today, target, grow=False),
            "released": rel.get("released"), "unplanned": unplanned, "changes": changes, "decisions": items,
            "postponed": sorted(put_off, key=tw._num), "lost_specs": lost, "queue": queue,
            "weeks": [(e,) + totals(line, e) for e in weeks_of(line, today)] + [(today, done, scope)],
            "usual": usual, "age": age, "stages": stages, "sprint": rep["active_sprint"],
            "quality": quality, "roles": roles, "follow_ups": follow, "window": {"old": len(old), "new": len(new)},
            "cost": {"parts": parts, "total": sum(cost.values()), "known": sum(bool(t["cost_by_role"]) for t in new)},
            "sources": (met or {}).get("sources") or {}, "settings": settings,
            "errors": rep["errors"] + errors + (["tw-metrics: " + met_error] if met_error else [])}
    if len(data["weeks"]) > 1 and data["weeks"][-2][0] == today:
        data["weeks"].pop()
    data["lights"] = lights(data, first_pass["after"])
    return data


def lights(d, first_pass):
    """Four signals, each {state: ok|mid|bad|none, ...facts}; no data is `none`, never ok."""
    f, s = d["forecast"], d["settings"]
    out = {}
    share = f.get("target_share")
    if f.get("why") == "finished":
        out["schedule"] = {"state": "ok", "why": "finished"}
    elif f.get("why"):
        out["schedule"] = {"state": "none", "why": "history"} if f["why"] == "short" else \
            {"state": "bad", "why": "diverges"} if d["target"] else {"state": "none", "why": "no_target"}
    elif share is None:
        out["schedule"] = {"state": "none", "why": "no_target"}
    else:
        out["schedule"] = {"state": "ok" if share >= .85 else "mid" if share >= .5 else "bad", "share": share}
    oldest, q = max(d["age"], key=lambda a: a["days"], default=None), d["queue"]
    idle = max((a for a in d["age"] if a["waits"] is not None), key=lambda a: a["waits"], default=None)
    blind = d["github"].get("applicable") and not d["github"].get("checked")
    if q["halted"]:
        out["flow"] = {"state": "bad", "why": "halted", "n": q["halted"]}
    elif not oldest and q["running"]:
        out["flow"] = {"state": "ok", "why": "running", "n": q["running"]}
    elif not oldest and not blind:
        out["flow"] = {"state": "ok", "why": "finished"} if d["scope"] and d["done"] >= d["scope"] else \
            {"state": "none", "why": "queued", "n": q["queued"]} if q["queued"] else {"state": "none", "why": "idle"}
    elif not oldest:
        out["flow"] = {"state": "none", "why": "blind"}
    elif d["usual"] is None:
        out["flow"] = {"state": "none", "why": "short"}
    else:
        ratio = oldest["days"] / d["usual"] if d["usual"] else 0
        if ratio <= 1 and idle and idle["waits"] > d["usual"]:
            ratio, oldest = 1.5, idle    # finished code left unchecked: attention, not "work is slow"
        out["flow"] = {"state": "none", "why": "blind"} if ratio <= 1 and blind else \
            {"state": "bad" if ratio >= 2 else "mid" if ratio > 1 else "ok", "oldest": oldest}
    fu = d["follow_ups"]
    grew = None not in (fu["after"], fu["before"]) and fu["after"] > fu["before"]
    if len(first_pass) < MIN_SAMPLE:
        out["quality"] = {"state": "mid" if grew else "none", "why": "short", "grew": grew}
    else:
        pct = 100 * sum(first_pass) / len(first_pass)
        out["quality"] = {"state": "bad" if pct < s["first_pass_bad"] else
                          "mid" if pct < s["first_pass_ok"] or grew else "ok", "pct": pct, "grew": grew}
    holds = max([i["holds"] for i in d["decisions"]] or [0])
    out["decisions"] = {"state": "ok" if not d["decisions"] else "bad" if holds >= s["holds_bad"] else "mid",
                        "holds": holds, "n": len(d["decisions"])}
    return out


def write(path, text):
    """Write the page whole or not at all; a file this tool did not write is left alone."""
    if os.path.lexists(path):
        try:
            with open(path, encoding="utf-8", errors="replace") as fh:
                ours = MARK in fh.read(2000)
        except OSError:
            ours = False
        if not ours or os.path.islink(path):
            raise ValueError("%s exists and is not a page of this command; name another file" % path)
    folder = os.path.dirname(os.path.abspath(path))
    os.makedirs(folder, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=folder, suffix=".html")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
        os.replace(tmp, path)
    except OSError:
        os.unlink(tmp)
        raise


def language_of(project):
    try:
        with open(os.path.join(project, ".teamwright", "config.yml"), encoding="utf-8") as fh:
            m = re.search(r"(?m)^language:\s*[\"']?([A-Za-z]+)", fh.read())
    except OSError:
        m = None
    return m.group(1).lower() if m else "en"


def render(data, lang="en"):
    return _load("tw-dashboard-page").page(data, lang, MARK, esc=lambda s: html.escape(str(s), quote=True))
