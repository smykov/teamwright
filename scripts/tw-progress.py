#!/usr/bin/env python3
"""tw-progress.py - progress report for the owner, behind /teamwright:progress (stdlib only, read-only).

Counts task records (docs/tasks/<ID>.md) by status, sprint, plan stage and area, and adds
what is next, what waits for the owner and what looks risky. The skill renders the JSON;
every number comes from the records, the plan and git, never from an agent's estimate.

  python3 tw-progress.py [--project PATH] [--json] [--sprint] [--html [FILE]]

`--sprint` gives only the open tasks of the active sprint (`active_sprint` in the JSON) and
what stands in the way of each. `--html` writes the owner's page (scripts/tw-dashboard.py) to
FILE, by default .teamwright/logs/progress.html, and prints its path: the only thing it writes.

Done means status DONE; DEFERRED tasks are counted separately and left out of the
percentages (their scope moved to the rca task that absorbed them).

Plan stage of a task: the stage in docs/plan.md ("## Stages" table) whose Scope names an
FR-NN that the task's title, design_ref or body names, by the FR-NN in the spec its design_ref
points to, or by the task ids the stage's Scope names. Area of a task: the configured area
(.teamwright/config.yml) whose source_dirs, test_dirs or workdir the task's analysis.seam names, else
its text; with a single area every task belongs to it. Tasks that match no area are listed
as `unassigned` - name the area's directory in the seam instead of guessing.

The next action, the ready queue and the owner decisions come from tw-next.py, so this
report and /teamwright:flow never disagree. A task worked in another git worktree on a
branch that names it (`tw/<ID>`, `task/<ID>`) is read from that worktree's record, as the
router does.

Per-project adaptation, written by `/teamwright:progress --adapt` (optional, committed):
.teamwright/progress.json
  {"areas": {"T-012": "ui"},                          area per task, wins over everything
   "area_rules": [{"area": "ui", "pattern": "regex"}], tried on seam, then text, before dirs
   "milestone": {"name": "MVP", "stages": ["0 — Skeleton", "1 — Core"]},   plan stages in it
   "sources": [{"kind": "spec-kit", "glob": "specs/*/tasks.md"}],   the spec tool's lists
   "extra_command": "python3 scripts/progress-extra.py"}   JSON on stdout -> "extra"
`sources` (scripts/tw-features.py) are counted: `overall` has records, spec tool and both
together, `by_feature` splits them, and an item a record stands for (its `design_ref` names
it) counts once, as the record. Sprints, stages and areas stay about records.
The extra command is the project's own reader for work kept outside docs/tasks/ (a spec
tool's task list not yet split into records, an issue tracker export); its output is
reported next to the records, never merged into their counts.
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
FR_RE = re.compile(r"\bFR-\d+\b")


def _load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def _section(text, heading):
    """Lines under `## <heading>` up to the next `## `."""
    out, inside = [], False
    for line in text.splitlines():
        if line.startswith("## "):
            if inside:
                break
            inside = line[3:].strip().lower().startswith(heading.lower())
            continue
        if inside:
            out.append(line)
    return out


def _rows(lines):
    """Data rows of the first markdown table in `lines` (header and separator skipped)."""
    rows = []
    for line in lines:
        if not line.strip().startswith("|"):
            if rows:
                break
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if all(set(c) <= set("-: ") for c in cells):
            continue
        rows.append(cells)
    return rows[1:]


def _placeholder(cell):
    return not cell or cell.startswith("<")


def records(project, task, only=None):
    """{id: extra fields tw-next does not keep: sprint, type, seam, text, recurrence_of}."""
    d = os.path.join(project, "docs", "tasks")
    out = {}
    if not os.path.isdir(d):
        return out
    for f in sorted(os.listdir(d)):
        if not re.fullmatch(r"(?:%s)\.md" % getattr(task, "TASK_ID", r"[A-Z][A-Z0-9]*-\d+"), f) \
                or (only and f[:-3] != only):  # <ID>.md only: not T-089.history.md
            continue
        text = _read(os.path.join(d, f))
        rec = task.parse(text)
        tid = (rec.get("id") if isinstance(rec.get("id"), str) else "") or f[:-3]
        s = lambda k: rec.get(k).strip() if isinstance(rec.get(k), str) else ""  # noqa: E731
        analysis = rec.get("analysis") if isinstance(rec.get("analysis"), dict) else {}
        body = task.body(text) if hasattr(task, "body") else ""
        out[tid] = {
            "sprint": s("sprint"),
            "type": s("type") or "feature",
            "seam": str(analysis.get("seam") or ""),
            "text": "\n".join([s("title"), s("design_ref"), body]),
            "recurrence_of": [x for x in re.split(r"[\s,\[\]'\"]+", s("recurrence_of")) if x],
            "class": s("class"),
            "verify_exception": s("verify_exception"),
            "absorbed_by": s("absorbed_by"),
            "dropped": s("dropped"),
            "feature": s("feature"),
            "design_ref": s("design_ref"),
            "open_items": len(re.findall(r"^\s*- \[ \]", body, re.M)),
        }
    return out


# files a design_ref may point to that name requirements of the whole product, not of one task
_NOT_SPECS = ("docs/requirements.md", "docs/plan.md", "docs/decisions.md", "docs/open-questions.md")


def link_specs(tw, project, extra):
    """Fill `spec_frs` of every record: the product's FR ids named in the spec its `design_ref` (or
    `feature`) points to: that file and the spec.md beside it. An indirect link: the spec says what
    it touches, not which of its tasks delivers it. Returns the ids whose design_ref names a file
    that is not there."""
    known = set(tw.requirements(project) or {}) | {f for s in stages_of(project) for f in s["frs"]}
    root, lost, seen = os.path.realpath(project), [], {}

    def frs(path):
        if path not in seen:
            seen[path] = set(FR_RE.findall(_read(path))) & known if os.path.isfile(path) else set()
        return seen[path]

    for tid, e in extra.items():
        found = set()
        m = re.search(r"[^\s()\[\]`'\"<>#]*(?:/|\.md)[^\s()\[\]`'\"<>#]*", e.get("design_ref") or "")
        if m and "://" not in m.group(0):
            tries = [os.path.realpath(os.path.join(root, base, m.group(0))) for base in ("", "docs/tasks")]
            path = next((p for p in tries if p.startswith(root + os.sep) and os.path.exists(p)), None)
            if path is None:
                lost.append(tid)
            elif os.path.relpath(path, root).replace(os.sep, "/") not in _NOT_SPECS:
                folder = path if os.path.isdir(path) else os.path.dirname(path)
                found = frs(path) | frs(os.path.join(folder, "spec.md"))
        if e.get("feature"):
            found |= frs(os.path.join(root, "specs", os.path.basename(e["feature"]), "spec.md"))
        e["spec_frs"] = sorted(found - set(FR_RE.findall(e["text"])), key=lambda x: int(x[3:]))
    return sorted(lost, key=tw._num)


_IDS = re.compile(r"\b((?!FR-|NFR-|OQ-)[A-Z][A-Z0-9]*)-(\d+)\b(?:\s*(?:\u2026|\.{2,3}|\u2013|\u2014|-|to)\s*(?:\1-)?(\d+)\b)?")


def ids_named(cell, ids):
    """The task ids of `ids` that a cell names, alone or in a range (`T-001 ... T-007`)."""
    out = []
    for m in _IDS.finditer(cell):
        lo, hi = int(m.group(2)), int(m.group(3) or m.group(2))
        out += [i for i in ids if i.rpartition("-")[0] == m.group(1) and lo <= int(i.rpartition("-")[2]) <= hi]
    return sorted(set(out), key=lambda i: (i.rpartition("-")[0], int(i.rpartition("-")[2])))


def areas_of(project, config):
    try:
        cfg = config.parse_yaml(_read(os.path.join(project, config.CONFIG))) or {}
    except Exception:  # a broken config is /teamwright:status's finding, not ours
        cfg = {}
    out = []
    for a in cfg.get("areas") or []:
        if isinstance(a, dict) and a.get("name"):
            dirs = []
            for k in ("source_dirs", "test_dirs", "workdir"):
                v = a.get(k) or []
                # "backend/src (*.spec.ts)": the directory is the first word
                dirs += [str(x).split()[0].rstrip("/") for x in (v if isinstance(v, list) else [v]) if str(x).strip()]
            out.append({"name": str(a["name"]), "dirs": dirs})
    return out


def area_of(tid, extra, areas, adapt=None):
    """The area whose directory the seam names (else the task text); the longest matching
    directory wins, so `src-tauri/src` is not read as `src`. progress.json overrides and
    rules come first."""
    adapt = adapt or {}
    if tid in (adapt.get("areas") or {}):
        return str(adapt["areas"][tid])
    for where in (extra["seam"], extra["text"]):
        for rule in adapt.get("area_rules") or []:
            try:
                if re.search(rule["pattern"], where, re.M):
                    return str(rule["area"])
            except (KeyError, TypeError, re.error):
                continue
    if len(areas) == 1:
        return areas[0]["name"]
    for where in (extra["seam"], extra["text"]):
        hits = [(len(d), a["name"]) for a in areas for d in a["dirs"]
                if re.search(r"(^|[\s`'\"(])" + re.escape(d) + r"(/|$|[\s`'\"):,;])", where, re.M)]
        if hits:
            return max(hits)[1]
        for a in areas:
            if re.search(r"\b" + re.escape(a["name"]) + r"\b", extra["seam"]):
                return a["name"]
    return "unassigned"


def stages_of(project):
    out = []
    gone = _load("tw-next").retired_frs(project)   # the owner retired them: not work of any stage
    for cells in _rows(_section(_read(os.path.join(project, "docs", "plan.md")), "Stages")):
        if len(cells) < 2 or _placeholder(cells[0]):
            continue
        out.append({
            "stage": cells[0],
            "scope": cells[1],
            "frs": sorted(set(FR_RE.findall(cells[1])) - gone, key=lambda x: int(x[3:])),
            "retired": sorted(set(FR_RE.findall(cells[1])) & gone, key=lambda x: int(x[3:])),
            "done_when": cells[2] if len(cells) > 2 and not _placeholder(cells[2]) else "",
            "target": cells[3] if len(cells) > 3 and not _placeholder(cells[3]) else "",
            "plan_status": cells[4] if len(cells) > 4 else "",
        })
    return out


def sprints_of(project):
    d = os.path.join(project, "docs", "sprints")
    out = {}
    if not os.path.isdir(d):
        return out
    for f in os.listdir(d):
        m = re.fullmatch(r"(\d+)\.md", f)
        if not m:
            continue
        text = _read(os.path.join(d, f))
        goal = next((l.strip() for l in _section(text, "Goal")
                     if l.strip() and not l.strip().startswith(("<!--", "<"))), "")
        dates = re.search(r"\*\*Dates:\*\*\s*(.+)", text)
        forks = [c[0] for c in _rows(_section(text, "Forks"))
                 if c and not _placeholder(c[0]) and (len(c) < 3 or _placeholder(c[2]) or "pending" in c[2].lower())]
        out[m.group(1)] = {"goal": goal, "dates": dates.group(1).strip() if dates and "<" not in dates.group(1) else "",
                           "pending_forks": forks}
    return out


def open_question_rows(project, oqs=None):
    """Unresolved rows of docs/open-questions.md: [{id, question}]. Closed is the router's
    rule (tw-next.py oq_status: any language, a decisions.md link, closed_patterns)."""
    tw = _load("tw-next")
    oqs = tw.open_questions(project) if oqs is None else oqs
    out = []
    for line in _read(os.path.join(project, "docs", "open-questions.md")).splitlines():
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) >= 2 and re.fullmatch(r"OQ-\d+", cells[0]) and not tw.oq_resolved(oqs, cells[0]):
            out.append({"id": cells[0], "question": cells[1][:160]})
    return out


def adaptation(project):
    """.teamwright/progress.json ({} when absent); a broken file is reported, not fatal."""
    path = os.path.join(project, ".teamwright", "progress.json")
    if not os.path.isfile(path):
        return {}, None
    try:
        data = json.loads(_read(path))
        return (data if isinstance(data, dict) else {}), None if isinstance(data, dict) else "not an object"
    except ValueError as e:
        return {}, "progress.json: %s" % e


def run_extra(project, cmd):
    try:
        r = subprocess.run(cmd, shell=True, cwd=project, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, "extra_command: %s" % e
    if r.returncode != 0:
        return None, "extra_command exited %d: %s" % (r.returncode, (r.stderr or r.stdout).strip()[-300:])
    try:
        return json.loads(r.stdout), None
    except ValueError:
        return None, "extra_command printed no JSON"


def _tally(tasks):
    done = sum(t["status"] == "DONE" for t in tasks)
    deferred = sum(t["status"] == "DEFERRED" for t in tasks)
    counted = len(tasks) - deferred
    return {"done": done, "total": counted, "deferred": deferred,
            "pct": round(100 * done / counted) if counted else None}


def _items_tally(items):
    done = sum(i["done"] for i in items)
    return {"done": done, "total": len(items), "deferred": 0, "pct": round(100 * done / len(items)) if items else None}


def _sum(a, b):
    done, total = a["done"] + b["done"], a["total"] + b["total"]
    return {"done": done, "total": total, "deferred": a["deferred"] + b["deferred"],
            "pct": round(100 * done / total) if total else None}


def features_of(project, tasks, extra):
    """(overall, by_feature, errors) over the spec tool's lists; (None, [], errors) without them."""
    ft = _load("tw-features")
    features, errors = ft.load(project)
    if not features:
        return None, [], errors
    of, stands = {}, {}
    for t in tasks:
        name, ids, _ = ft.feature_of(extra.get(t["id"]) or {}, features)
        of[t["id"]] = name
        for i in ids:
            stands.setdefault((name, i), []).append(t)
    rows, free_all = [], []
    for f in features:
        recs = [t for t in tasks if of[t["id"]] == f["name"]]
        free = [i for i in f["items"] if (f["name"], i["id"]) not in stands]
        free_all += free
        ms = [i for i in f["items"] if i["milestone"]]
        # a milestone item a record stands for is done when its records are
        ms_done = sum(all(t["status"] == "DONE" for t in stands[(f["name"], i["id"])])
                      if (f["name"], i["id"]) in stands else i["done"] for i in ms)
        rows.append(dict(_sum(_tally(recs), _items_tally(free)), feature=f["name"], dir=f["dir"],
                         records=_tally(recs), spec_tool=_items_tally(free), with_record=len(f["items"]) - len(free),
                         milestone={"name": "MVP", "done": ms_done, "total": len(ms), "deferred": 0,
                                    "pct": round(100 * ms_done / len(ms))} if ms else None,
                         open_items=["%s:%s" % (f["name"], i["id"]) for i in free if not i["done"]],
                         # the list and the record disagree: one of them was not updated
                         out_of_step=["%s:%s" % (f["name"], i["id"]) for i in f["items"]
                                      if (f["name"], i["id"]) in stands and i["done"] != all(
                                          t["status"] == "DONE" for t in stands[(f["name"], i["id"])])]))
    rest = [t for t in tasks if of[t["id"]] is None]
    if rest:
        rows.append(dict(_tally(rest), feature=None, dir=None, records=_tally(rest), spec_tool=_items_tally([]),
                         with_record=0, milestone=None, open_items=[], out_of_step=[]))
    recs, spec = _tally(tasks), _items_tally(free_all)
    return {"all": _sum(recs, spec), "records": recs, "spec_tool": spec}, rows, errors


def report(project):
    tw = _load("tw-next")
    task, config = tw._load_helpers(project)
    st = tw.state_of(project, config)
    follow_items = getattr(task, "follow_ups", lambda _d: [])(os.path.join(project, "docs", "tasks"))
    base = tw.load_tasks(project, task)
    if base is None:
        return {"installed": False, "reason": "no docs/tasks/ - run /teamwright:adopt or /teamwright:init first"}
    extra = records(project, task)
    # a task worked in another worktree (tw/<ID>, task/<ID>): its record there is the current one
    _own, wts = tw.with_worktrees(project, task, base)
    for tid, wt in wts.items():
        extra.update(records(wt["path"], task, only=tid))
    link_specs(tw, project, extra)
    areas = areas_of(project, config)
    adapt, adapt_error = adaptation(project)
    tasks = []
    for tid, t in base.items():
        e = extra.get(tid) or {"sprint": "", "type": "feature", "seam": "", "text": t["title"], "recurrence_of": []}
        tasks.append(dict(t, sprint=e["sprint"], type=e["type"], area=area_of(tid, e, areas, adapt),
                          frs=sorted(set(FR_RE.findall(e["text"]))), spec_frs=e.get("spec_frs") or [], recurrence_of=e["recurrence_of"]))
    tasks = tw._sorted(tasks)

    by_status = {}
    for t in tasks:
        by_status[t["status"]] = by_status.get(t["status"], 0) + 1

    sprint_meta = sprints_of(project)
    sprint_ids = sorted(set(sprint_meta) | {t["sprint"] for t in tasks if t["sprint"]},
                        key=lambda x: int(x) if x.isdigit() else 10 ** 9)
    active = max((int(s) for s in sprint_meta), default=None)
    by_sprint = []
    for s in sprint_ids:
        sel = [t for t in tasks if t["sprint"] == s]
        tal = _tally(sel)
        meta = sprint_meta.get(s, {})
        by_sprint.append(dict(tal, sprint=s, goal=meta.get("goal", ""), dates=meta.get("dates", ""),
                              active=s.isdigit() and int(s) == active,
                              closed=bool(sel) and all(t["status"] in ("DONE", "DEFERRED") for t in sel),
                              pending_forks=meta.get("pending_forks", [])))

    by_area = []
    names = [a["name"] for a in areas]
    names += sorted({t["area"] for t in tasks} - set(names) - {"unassigned"})
    for name in names + ["unassigned"]:
        sel = [t for t in tasks if t["area"] == name]
        if sel or name != "unassigned":
            by_area.append(dict(_tally(sel), area=name))

    by_stage, current = [], None
    for sg in stages_of(project):
        by_id = ids_named(sg["scope"], [t["id"] for t in tasks])
        sel = [t for t in tasks if (set(t["frs"]) | set(t["spec_frs"])) & set(sg["frs"]) or t["id"] in by_id]
        direct = {f for t in sel for f in t["frs"]}
        covered = direct | {f for t in sel for f in t["spec_frs"]}
        tal = _tally(sel)
        row = dict(tal, stage=sg["stage"], target=sg["target"], done_when=sg["done_when"],
                   plan_status=sg["plan_status"], frs=sg["frs"],
                   frs_without_tasks=[f for f in sg["frs"] if f not in covered],
                   # reached only through the spec a task's design_ref points to
                   frs_by_spec=[f for f in sg["frs"] if f in covered and f not in direct],
                   tasks=[t["id"] for t in sel], tasks_named=by_id,
                   by_area={a: _tally([t for t in sel if t["area"] == a])
                            for a in sorted({t["area"] for t in sel})})
        if current is None and (row["frs_without_tasks"] or not sel and (sg["frs"] or not sg["retired"]) or tal["done"] < tal["total"]):
            current = sg["stage"]
        by_stage.append(row)

    milestone = None
    ms = adapt.get("milestone") if isinstance(adapt.get("milestone"), dict) else None
    if ms and ms.get("stages"):
        names_ = [str(x) for x in ms["stages"]]
        rows = [sg for sg in by_stage if sg["stage"] in names_]
        of = {i for sg in rows for i in sg["tasks"]}
        sel = [t for t in tasks if t["id"] in of]
        milestone = dict(_tally(sel), name=str(ms.get("name") or "milestone"), stages=names_,
                         missing_stages=[n for n in names_ if n not in {sg["stage"] for sg in rows}],
                         frs_without_tasks=[f for sg in rows for f in sg["frs_without_tasks"]],
                         by_area={a: _tally([t for t in sel if t["area"] == a])
                                  for a in sorted({t["area"] for t in sel})})

    extra_out, extra_error = (None, None)
    if adapt.get("extra_command"):
        extra_out, extra_error = run_extra(project, str(adapt["extra_command"]))

    overall, by_feature, feature_errors = features_of(project, tasks, extra)

    oqs = tw.open_questions(project)
    if hasattr(tw, "mark_delivered"):
        tw.mark_delivered(project, base, st)  # the router's rule: deploying tasks wait for DRAIN
    cands = tw.candidates(base, st, oqs)
    kc = tw.kit_config()
    release = tw.release_state(project, kc.read_process(os.path.join(project, kc.CONFIG)), base)
    cands = tw.apply_release_prep(cands, release)  # as the router: code waits for day 0
    nxt = cands[0] if cands else tw._d("idle", None, "nothing actionable - plan the next sprint")
    owner = [{"action": c["action"], "task": c["task"], "reason": c["reason"]}
             for c in cands if c["ask_owner"] and c["action"] != "start"]
    ready = [{"task": c["task"], "reason": c["reason"]} for c in cands if c["action"] == "start"]

    open_ = [t for t in tasks if t["status"] not in ("DONE", "DEFERRED")]
    risks = {
        "verify_fail": [t["id"] for t in open_ if t["status"] == "VERIFY_FAIL"],
        "open_rca": [t["id"] for t in open_ if t["type"] == "rca"],
        "recurrences": [{"task": t["id"], "of": t["recurrence_of"]} for t in open_ if t["recurrence_of"]],
        "two_plus_review_rounds": [{"task": t["id"], "rounds": t["review_rounds"]}
                                   for t in open_ if t["review_rounds"] >= 2],
        "warnings": tw.warnings_for(base, oqs) + tw.feature_warnings(project, base),
    }

    def g(*a):
        rc, out = tw.git(project, *a)
        return out.strip() if rc == 0 else ""

    github = _github(project)
    behind = g("rev-list", "--count", "HEAD..@{u}")
    return {
        "installed": True,
        "mode": st.get("mode"),
        "paused": st.get("pause"),
        "total": overall["all"] if overall else _tally(tasks),
        "overall": overall,      # null without `sources` in the adaptation
        "by_feature": by_feature,
        "by_status": dict(sorted(by_status.items())),
        "by_sprint": by_sprint,
        "active_sprint": sprint_left(tw, task, project, tasks, extra, cands, oqs, github),
        "by_area": by_area,
        # not analysed yet = no seam: the area is known after analysis, not a gap in the record
        "unassigned": [{"task": t["id"], "analysed": bool((extra.get(t["id"]) or {}).get("seam"))}
                       for t in tasks if t["area"] == "unassigned" and t["status"] != "DEFERRED"],
        "by_stage": by_stage,
        "current_stage": current,
        "milestone": milestone,
        "adapted": bool(adapt),
        "adaptation_notes": os.path.isfile(os.path.join(project, ".teamwright", "progress.md")),
        "extra": extra_out,
        "errors": [e for e in [adapt_error, extra_error] + feature_errors if e],
        "next": {"action": nxt["action"], "task": nxt["task"], "reason": nxt["reason"]},
        # the first release (process.release): day-0 checklist, day N of the deadline, FR done
        "release": release,
        "ready": ready[:5],
        "in_flight": [{"task": t["id"], "status": t["status"], "title": t["title"]} for t in open_
                      if t["status"] not in ("TODO", "BLOCKED")],
        "owner": {"decisions": owner,
                  "open_questions": open_question_rows(project, oqs),
                  "pending_forks": [{"sprint": s["sprint"], "fork": f} for s in by_sprint for f in s["pending_forks"]]},
        "risks": risks,
        "github": github,
        # review findings below the blocking threshold: each task's own record, older sprint tasks
        "follow_ups": {"open_items": len(follow_items),
                       "needs_task": sum(1 for i in follow_items if i["needs_task"]),
                       "tasks": [t["id"] for t in open_ if (extra.get(t["id"]) or {}).get("class") == "review-follow-up"]},
        "git": {"branch": st.get("branch"), "head": g("log", "-1", "--format=%h %s (%cr)"),
                "recent": g("log", "-5", "--format=%h %s").splitlines(),
                "uncommitted": len(st.get("dirty_files") or []) + (st.get("untracked") or 0),
                "unpushed": st.get("unpushed") or 0,
                "behind": int(behind) if behind.isdigit() else None},
    }


def _github(project):
    return _load("tw-github").queue(project)


MAX_BRANCHES = 50   # task branches read for records, newest first


def branch_records(tw, task, project):
    """({id: {branch, status, title, sprint}}, branches left unread): the task records on
    `task/<ID>` / `tw/<ID>` branches, local or already fetched, that are not merged into this
    checkout. Only a record this checkout has never had: after a squash merge the old branch
    still counts as unmerged, but its record is in the history here (or on the upstream, when this
    checkout is behind it) and says nothing new."""
    try:
        cap = int(os.environ.get("TEAMWRIGHT_PROGRESS_BRANCHES") or MAX_BRANCHES)
    except ValueError:
        cap = MAX_BRANCHES
    rx = tw.branch_re(task)
    rc, out = tw.git(project, "for-each-ref", "--no-merged", "HEAD", "--sort=refname", "--sort=-committerdate",
                     "--format=%(refname)", "refs/heads", "refs/remotes")
    refs = []
    for ref in out.split() if rc == 0 else []:
        short = ref.split("/", 2)[2]
        m = rx.match(short if ref.startswith("refs/heads/") else short.partition("/")[2])
        if m:
            refs.append((ref, short, m.group(1)))
    found = {}
    past = ["HEAD"] + (["@{u}"] if tw.git(project, "rev-parse", "-q", "--verify", "@{u}")[0] == 0 else [])
    for ref, short, tid in refs[:cap]:
        path = "docs/tasks/%s.md" % tid
        rc, blob = tw.git(project, "rev-parse", "-q", "--verify", "%s:%s" % (ref, path))
        if rc or tid in found:
            continue
        _, hist = tw.git(project, "log", "--format=", "--raw", "--no-abbrev", *past, "--", path)
        if blob.strip() in hist:
            continue
        rc, text = tw.git(project, "show", "%s:%s" % (ref, path))
        rec = task.parse(text) if rc == 0 else {}
        s = lambda k: rec.get(k).strip() if isinstance(rec.get(k), str) else ""  # noqa: E731,B023
        found[tid] = {"branch": short, "status": task.status(rec) or "TODO", "title": s("title"),
                      "sprint": s("sprint")}
    return found, max(0, len(refs) - cap)


def sprint_left(tw, task, project, tasks, extra, cands, oqs, github):
    """The active sprint's tasks that are not DONE, in the sprint file's order, each with the
    facts that stand in its way (`problems`, empty = no blockers). A task belongs to the sprint
    when its record names it (`sprint:`) or the file's `## Tasks` table lists it. None without a
    sprint file. DEFERRED tasks are kept, marked by status and `absorbed_by`, and not counted."""
    sp = tw.active_sprint(project, task)
    if not sp:
        return None
    by_id = {t["id"]: t for t in tasks}
    is_open = lambda t: t["status"] not in tw.CLOSED  # noqa: E731
    in_work = lambda t: is_open(t) and t["status"] not in ("TODO", "BLOCKED")  # noqa: E731
    mine = [by_id[i] for i in sp["tasks"] if i in by_id]
    mine += [t for t in tasks if t["id"] not in sp["tasks"]
             and t["sprint"].isdigit() and int(t["sprint"]) == sp["number"]]
    mine = [t for t in mine if t["status"] != "DONE"]
    ids = {t["id"] for t in mine}
    away, unread = branch_records(tw, task, project)
    here = lambda s: s.isdigit() and int(s) == sp["number"]  # noqa: E731
    only = [dict(id=i, **{k: r[k] for k in ("title", "status", "branch")}) for i, r in sorted(
        away.items(), key=lambda kv: tw._num(kv[0])) if i not in by_id and (i in sp["tasks"] or here(r["sprint"]))]
    par = _load("tw-parallel")
    # the sprint's own open tasks and whatever is in work outside it: these can collide now
    shared = par.overlaps_of({t["id"]: par.seam_paths((extra.get(t["id"]) or {}).get("seam"))
                              for t in tasks if is_open(t) and (t["id"] in ids or in_work(t))})
    queue = {i["task"]: i for i in github.get("issues") or [] if i.get("task")}
    prs = {p["task"]: p for p in github.get("pull_requests") or []}
    asks = {}
    for c in cands:
        if c["task"] and c["ask_owner"] and c["action"] != "start":
            asks.setdefault(c["task"], c["reason"])
    pick = lambda d, keys: {k: d.get(k) for k in keys} if d else None  # noqa: E731
    rows = []
    for t in mine:
        tid = t["id"]
        issue, pr = queue.get(tid), prs.get(tid)
        # a task worked in another worktree is already read from its branch
        br = away.get(tid) if not t.get("in_worktree") else None
        row = {"id": tid, "title": t["title"], "status": t["status"], "priority": t["priority"],
               "branch_status": {"branch": br["branch"], "status": br["status"]}
               if br and br["status"] != t["status"] else None,
               "in_work": in_work(t), "in_sprint_file": not sp["tasks"] or tid in sp["tasks"],
               "blocked_on": t["blocked_on"],
               "waits_for": [d for d in t["depends_on"] if d not in by_id or by_id[d]["status"] != "DONE"],
               "overlaps": shared.get(tid, []),
               "absorbed_by": (extra.get(tid) or {}).get("absorbed_by") or None,
               "dropped": (extra.get(tid) or {}).get("dropped") or None,
               "issue": pick(issue, ("number", "state", "url", "note")),
               "pull_request": pick(pr, ("number", "url", "no_checks", "failed_checks"))}
        p = []
        add = lambda kind, text: p.append({"kind": kind, "text": text})  # noqa: E731,B023
        if is_open(t):
            blocked = tw.blockers(t, oqs)
            if blocked:
                add("blocked", "blocked on: " + ", ".join(blocked))
            elif t["status"] == "BLOCKED":
                add("blocked", "BLOCKED, " + ("`blocked_on` is resolved: the task can move on"
                                              if t["blocked_on"] else "no reason recorded"))
            if t["status"] == "VERIFY_FAIL":
                n = max([r for r, _ in task.verify_rounds(project, tid)] or [0])
                add("verify", "verification failed" + (": docs/tasks/%s.verify/%d.md" % (tid, n) if n
                                                       else ", no verify record"))
            # finished code waits for its own verification, not for the tasks it was built on
            if t["status"] in ("CODE_COMPLETE", "DEPLOYED", "VERIFIED"):
                row["waits_for"] = []
            if row["waits_for"]:
                add("depends", "waits for " + ", ".join(
                    "%s (%s)" % (d, by_id[d]["status"] if d in by_id else "no record") for d in row["waits_for"]))
            if row["overlaps"]:
                add("overlap", "same files as " + ", ".join(row["overlaps"]))
            if issue and issue["state"] in ("stalled", "failed", "stopped"):
                add("chain", "chain %s: Issue #%s" % (issue["state"], issue["number"]))
            if pr and pr.get("failed_checks"):
                add("ci", "red CI on pull request #%s: %s" % (pr["number"], ", ".join(pr["failed_checks"])))
            if tid in asks and not any(x["kind"] == "blocked" for x in p):
                add("owner", "needs the owner: " + asks[tid])
        row["problems"] = p
        rows.append(row)
    return {"sprint": str(sp["number"]), "path": sp["path"], "github_checked": bool(github.get("checked")),
            "github_applicable": bool(github.get("applicable")),
            "count": sum(is_open(t) for t in mine), "open_tasks": rows,
            "branch_only": only, "branches_skipped": unread,
            "no_record": [i for i in sp["tasks"] if i not in by_id and i not in away]}


def _pct(t):
    return "%d/%d%s" % (t["done"], t["total"], " (%d%%)" % t["pct"] if t["pct"] is not None else "")


def human_sprint(r):
    if not r.get("installed"):
        return "teamwright progress: " + r["reason"]
    a = r["active_sprint"]
    if not a:
        return "no active sprint"
    lines = ["sprint %s: %d open task(s)%s" % (
        a["sprint"], a["count"], " (GitHub not checked)" if a["github_applicable"] and not a["github_checked"] else "")]
    rows = [t for t in a["open_tasks"] if t["status"] != "DEFERRED"]
    rows = [t for t in rows if t["in_work"]] + [t for t in rows if not t["in_work"]]
    for n, t in enumerate(rows, 1):
        lines.append("  %d. %s: %s. %s. %s%s" % (
            n, t["id"], t["title"], t["status"] + (
                " (%(status)s on %(branch)s)" % t["branch_status"] if t["branch_status"] else ""), "; ".join(p["text"] for p in t["problems"]) or "No blockers",
            "" if t["in_sprint_file"] else " (not in %s)" % a["path"]))
    for t in a["open_tasks"]:
        if t["status"] == "DEFERRED":
            lines.append("  - %s: DEFERRED%s" % (t["id"], ", continued by " + t["absorbed_by"]
                                                if t["absorbed_by"] else
                                                ", dropped (%s)" % t["dropped"] if t["dropped"] else ""))
    lines += ["  - %(id)s: %(status)s, only on %(branch)s" % t for t in a["branch_only"]]
    lines += ["  - %s: in %s, no task record" % (i, a["path"]) for i in a["no_record"]]
    if a["branches_skipped"]:
        lines.append("  %d older task branch(es) not read" % a["branches_skipped"])
    return "\n".join(lines)


def human(r):
    if not r.get("installed"):
        return "teamwright progress: " + r["reason"]
    lines = ["teamwright progress",
             "  done: %s%s | mode: %s | branch: %s%s" % (
                 _pct(r["total"]), ", deferred %d" % r["total"]["deferred"] if r["total"]["deferred"] else "",
                 r["mode"] or "-", r["git"]["branch"] or "-", " | PAUSED" if r["paused"] else ""),
             "  status: " + (", ".join("%s %d" % kv for kv in r["by_status"].items()) or "no tasks")]
    o = r.get("overall")
    if o:
        lines.append("  of these: task records %s, spec tool items without a record %s" % (
            _pct(o["records"]), _pct(o["spec_tool"])))
    for f in r.get("by_feature") or []:
        lines.append("  feature %s: %s%s%s" % (
            f["feature"] or "(none)", _pct(f), ", MVP " + _pct(f["milestone"]) if f["milestone"] else "",
            ", list and record disagree: " + ", ".join(f["out_of_step"]) if f["out_of_step"] else ""))
    for s in r["by_sprint"]:
        lines.append("  sprint %s%s: %s%s" % (s["sprint"], " (active)" if s["active"] else "", _pct(s),
                                             " - " + s["goal"] if s["goal"] else ""))
    for a in r["by_area"]:
        lines.append("  area %s: %s" % (a["area"], _pct(a)))
    for sg in r["by_stage"]:
        lines.append("  stage %s: %s%s" % (sg["stage"], _pct(sg) if sg["tasks"] else "not linked to tasks",
                                          ", no tasks for " + ", ".join(sg["frs_without_tasks"])
                                          if sg["frs_without_tasks"] else ""))
    m = r.get("milestone")
    if m:
        lines.append("  %s: %s%s" % (m["name"], _pct(m), ", no tasks for " + ", ".join(m["frs_without_tasks"])
                                    if m["frs_without_tasks"] else ""))
    for e in r.get("errors") or []:
        lines.append("  error: " + e)
    n = r["next"]
    lines += ["", "next: %s%s - %s" % (n["action"], " " + n["task"] if n["task"] else "", n["reason"])]
    for d in r["owner"]["decisions"]:
        lines.append("  owner: %s%s - %s" % (d["action"], " " + d["task"] if d["task"] else "", d["reason"]))
    for q in r["owner"]["open_questions"]:
        lines.append("  open question %s: %s" % (q["id"], q["question"]))
    g = r["github"]
    if g.get("checked"):
        if g["issues"] or g["pull_requests"]:
            lines.append("")
            lines.append("autonomous queue: " + (", ".join("%s %d" % kv for kv in g["counts"].items()) or "empty"))
        for i in g["issues"]:
            lines.append("  #%d %s %s%s" % (i["number"], i["task"] or "-", i["state"],
                                            " (%s)" % i["stage"] if i["stage"] else ""))
        for p in g["pull_requests"]:
            lines.append("  pull request #%d %s waits for the owner%s" % (
                p["number"], p["task"], ": no CI ran on it" if p.get("no_checks") else ""))
    elif g.get("applicable"):
        lines += ["", "autonomous queue: not checked - " + g.get("reason", "")]
    return "\n".join(lines)


def write_html(project, path):
    dash = _load("tw-dashboard")
    data = dash.build(project)
    if not data.get("installed"):
        print("teamwright progress: " + data["reason"])
        return 0
    out = os.path.abspath(path) if path else os.path.join(project, dash.DEFAULT_OUT)
    try:
        dash.write(out, dash.render(data, dash.language_of(project)))
    except (OSError, ValueError) as e:
        print("tw-progress: page not written: %s" % e, file=sys.stderr)
        return 1
    print(out)
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--project", default=os.getcwd(), help="project root (default: cwd)")
    ap.add_argument("--json", action="store_true", help="machine-readable output")
    ap.add_argument("--sprint", action="store_true", help="only the open tasks of the active sprint")
    ap.add_argument("--html", nargs="?", const="", metavar="FILE",
                    help="write the owner's page as one HTML file (default .teamwright/logs/progress.html)")
    args = ap.parse_args(argv)
    project = os.path.abspath(args.project)
    if not os.path.isdir(project):
        print("tw-progress: no such project: %s" % project, file=sys.stderr)
        return 2
    if args.html is not None:
        if args.json or args.sprint:
            ap.error("--html goes without --json and --sprint")
        return write_html(project, args.html)
    r = report(project)
    show = human
    if args.sprint:
        show = human_sprint
        r = {k: r[k] for k in ("installed", "reason", "active_sprint") if k in r}
    print(json.dumps(r, indent=2, ensure_ascii=False) if args.json else show(r))
    return 0


if __name__ == "__main__":
    sys.exit(main())
