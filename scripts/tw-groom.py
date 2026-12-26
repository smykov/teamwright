#!/usr/bin/env python3
"""tw-groom.py - facts about the open backlog before a sprint (stdlib only, read-only).

Nothing keeps open task records true between their creation and their start. This script
finds the records a person (or /teamwright:sprint) should look at before choosing work, and
the plan stages the records do not cover. It writes nothing and decides nothing: each
finding names its evidence, and the owner says what happens to the record.

  python3 tw-groom.py [--project P] [--json] [--old-days N]
  python3 tw-groom.py [--project P] [--json] --check FILE|-     (proposals of /teamwright:groom)

Per record (open = not DONE or DEFERRED):
  possibly-done      TODO/BLOCKED, and a commit after the record's last change names the task
  seam-changed       TODO/BLOCKED, and files in its seam changed after the record's last change
  missing-path       a seam path, or a Context path with a line reference (`a.py:12`), does not exist
  no-seam            TODO with no seam path: overlaps cannot be computed until analysis
  settled            BLOCKED, or blocked_on set, and everything it names is answered or closed
  inherits-priority  an open task of higher priority waits on it (depends_on, transitively)
  old                no change to the record for N days (default 90)
  too-large          a from-follow-up task with more open checklist items than one chain takes
  duplicate          another open task with the same title, or the same class and an
                     overlapping seam
  absorbed-done      DEFERRED, and its absorbed_by task is DONE: check the remainder
  nothing-left       not finished, yet every Acceptance item is checked, with no open follow-up
                     and no unfinished dependency
  depends-on-deferred  waits for a DEFERRED task, so it never gets ready
  dropped-no-decision  DEFERRED with `dropped:` that names no row of docs/decisions.md
Per open task, `remaining` (--json): open Acceptance items with their numbers, open follow-ups,
unfinished dependencies, status and stage, and what the owner dismissed for it.
Per requirement (FR-NN of section 4 of docs/requirements.md, not the retired ones):
  fr-no-task         no task names it, or only dropped ones (not for `After release`)
  fr-unverified      its tasks are finished, and none has written tests or a PASS verify record
  fr-decided-since   a row of docs/decisions.md newer than the requirement's line names it
  fr-open-question   it names an unanswered OQ-NN
  retired-no-decision  in the `Retired` list with no row of docs/decisions.md
Per open task also: names-retired-fr, names-unknown-fr (no requirement or spec has that id).
Per plan stage (docs/plan.md, Stages table; tasks belong to a stage by the FR-NN they name):
  stage-empty, frs-without-tasks, release-stage-empty, plan-status-stale, and
  milestone-stage-missing (a milestone stage in .teamwright/progress.json not in the plan).

--check reads a JSON list of proposals and says which may go to the owner:
  {"id", "action", "target"?, "priority"?, "reason", "evidence": [{"item"?: N, "ref"}]}
  action  keep | narrow | done | absorbed | duplicate | drop | split | priority | ask
  ref     a commit of this branch, a path (`a.py:12`), or a task id
Refused: a ref, id or target that does not exist, a loop of targets, two proposals for a task.
`done` needs a ref for every Acceptance item: otherwise it becomes `narrow`, and `ask` when the
task has no Acceptance. A proposal listed in docs/tasks/_groom-dismissed.jsonl is left out
until the task's record or the files of its seam change.
"""
import argparse
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
FOLLOW_UP_MAX = 10   # open checklist items one from-follow-up task may hold
OLD_DAYS = 90
DISMISSED = "docs/tasks/_groom-dismissed.jsonl"
ACTIONS = ("keep", "narrow", "done", "absorbed", "duplicate", "drop", "split", "priority", "ask")
FR_ACTIONS = ("keep", "after-release", "retire", "rework", "task", "ask")   # proposals for an FR-NN
SECOND_CHECK = ("done", "absorbed", "duplicate")   # a checkable claim that closes a task
RELEASE_RE = re.compile(r"(?i)\b(release|ship(ped|ping)?|launch|e2e|end-to-end|go-live)\b|релиз|выпуск")
NOT_STARTED_RE = re.compile(r"(?i)^\W*(not started|planned|todo)\b|^\W*не\s+начат")
PATH_RE = re.compile(r"`([^`\s<>*]+)`")
# a Context path is checked only with a line reference (`app/a.py:12`): it claims the file
# exists. A bare path may be a file the task will create, a MIME type or a branch name.
LINE_REF_RE = re.compile(r":\d+([-:]\d+)?$")


def _load(name):
    spec = importlib.util.spec_from_file_location(name.replace("-", "_"), os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _git(project, *args):
    r = subprocess.run(["git", "-C", project] + list(args), capture_output=True, text=True)
    return r.returncode, r.stdout


def record_history(project, tid):
    """(last change commit, last change epoch, first commit epoch) of docs/tasks/<ID>.md;
    (None, None, None) when the record is not committed."""
    rc, out = _git(project, "log", "--format=%H %ct", "--", "docs/tasks/%s.md" % tid)
    lines = [l.split() for l in out.splitlines() if l.strip()] if rc == 0 else []
    if not lines:
        return None, None, None
    return lines[0][0], int(lines[0][1]), int(lines[-1][1])


def commits_naming(project, tid, since):
    """Commits after `since` whose message names the task id as a whole word."""
    rc, out = _git(project, "log", "--format=%x00%h %s%n%b", "--fixed-strings", "--grep=" + tid, "%s..HEAD" % since)
    if rc != 0:
        return []
    word = re.compile(r"(?<![\w-])%s(?![\w-])" % re.escape(tid))
    found = []
    for chunk in out.split("\x00"):
        if chunk.strip() and word.search(chunk):
            found.append(chunk.strip().splitlines()[0])
    return found


def commits_touching(project, paths, since):
    rc, out = _git(project, "log", "--format=%h %s", "%s..HEAD" % since, "--", *paths)
    return [l for l in out.splitlines() if l.strip()] if rc == 0 else []


def _paths_in(text, line_refs_only=False):
    out = []
    for m in PATH_RE.finditer(text or ""):
        if line_refs_only and not LINE_REF_RE.search(m.group(1)):
            continue
        p = re.sub(r"(:\d+([-:]\d+)?|#.*)$", "", m.group(1)).rstrip("/.,;")
        if "/" in p and not p.startswith(("http:", "https:", "/", "~")) and "://" not in p and p not in out:
            out.append(p)
    return out


def acceptance(task, text):
    """[(number, done, text)] of the record's Acceptance items, numbered from 1."""
    items = re.findall(r"(?m)^\s*[-*]\s*\[([ xX])\]\s*(.*)$", task.section(text, "Acceptance"))
    return [(n, mark != " ", body.strip()) for n, (mark, body) in enumerate(items, 1)]


def decision_rows(project):
    try:
        text = open(os.path.join(project, "docs", "decisions.md"), encoding="utf-8", errors="replace").read()
    except OSError:
        return set()
    return set(re.findall(r"(?m)^\|\s*(\d+)\s*\|", text))


def dismissed(project):
    """{(task, action, target): state} of docs/tasks/_groom-dismissed.jsonl, last line wins."""
    out = {}
    try:
        lines = open(os.path.join(project, *DISMISSED.split("/")), encoding="utf-8", errors="replace").read()
    except OSError:
        return out
    for line in lines.splitlines():
        try:
            r = json.loads(line)
            out[(r["task"], r["action"], r.get("target") or "")] = r.get("state")
        except (ValueError, KeyError, TypeError, AttributeError):
            continue
    return out


def state_of(project, tid, seam_paths):
    """A fingerprint of the record and the files of its seam, as they are in the tree."""
    h = hashlib.sha256()
    files = ["docs/tasks/%s.md" % tid]
    if seam_paths:
        rc, out = _git(project, "ls-files", "-co", "--exclude-standard", "--", *sorted(seam_paths))
        files += sorted(set(out.splitlines())) if rc == 0 else []
    for f in files:
        h.update(f.encode() + b"\0")
        try:
            h.update(open(os.path.join(project, f), "rb").read())
        except OSError:
            h.update(b"missing")
    return h.hexdigest()[:16]


def _line_times(project, rel):
    """{line number: epoch of its last change} by git blame; {} when the file is not committed."""
    rc, out = _git(project, "blame", "--line-porcelain", "--", rel)
    times, n = {}, None
    for line in out.splitlines() if rc == 0 else []:
        m = re.match(r"^[0-9a-f]{40,64} \d+ (\d+)", line)
        if m:
            n = int(m.group(1))
        elif line.startswith("committer-time ") and n:
            times[n] = int(line.split()[1])
    return times


def _decisions_naming(project):
    """{FR id: [(row number, epoch)]} from docs/decisions.md."""
    try:
        lines = open(os.path.join(project, "docs", "decisions.md"), encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        return {}
    times, out = _line_times(project, "docs/decisions.md"), {}
    for n, line in enumerate(lines, 1):
        m = re.match(r"^\|\s*(\d+)\s*\|", line)
        for fr in set(re.findall(r"\bFR-\d+\b", line)) if m else ():
            out.setdefault(fr, []).append((m.group(1), times.get(n, 0)))
    return out


def _spec_ids(project):
    """FR ids named outside section 4: the inherited block and the specs number their own."""
    rc, out = _git(project, "grep", "-hoE", "--untracked", r"FR-[0-9]+", "--", "docs/requirements.md",
                   "docs/requirements.inherited.md", "specs", "openspec")
    return set(out.split()) if rc == 0 else set()


def fr_state(row):
    """A fingerprint of a requirement: what a dismissal holds for."""
    return hashlib.sha256(("%s\n%s" % (row["list"], row["text"])).encode("utf-8")).hexdigest()[:16]


def requirement_facts(project, nxt, tasks, frs_of, oqs):
    """[{id, text, list, tasks, findings, dismissed}] per FR-NN in force; None without
    docs/requirements.md. NFR-NN are not looked at."""
    reqs = nxt.requirements(project)
    if reqs is None:
        return None
    rows, decided, since = [], decision_rows(project), _decisions_naming(project)
    times, gone = _line_times(project, "docs/requirements.md"), dismissed(project)
    for fr in sorted(reqs, key=lambda x: int(x[3:])):
        r, findings = reqs[fr], []
        add = lambda kind, detail, evidence=(): findings.append(  # noqa: E731
            {"kind": kind, "detail": detail, "evidence": list(evidence)})
        named = [t for t in tasks.values() if fr in frs_of[t["id"]]]
        live = [t for t in named if not (t["status"] == "DEFERRED" and t.get("dropped"))]
        if r["list"] == "retired":
            m = re.search(r"decisions\.md\s*#\s*(\d+)", r["note"])
            if not m or m.group(1) not in decided:
                add("retired-no-decision", "`%s` names no row of docs/decisions.md: retiring a requirement is "
                    "the owner's decision" % r["note"])
        else:
            if not live and not r["list"]:
                add("fr-no-task", "only dropped tasks name it" if named else "no task names it",
                    [t["id"] for t in named])
            done = [t for t in live if t["status"] == "DONE"]
            if done and all(t["status"] in nxt.CLOSED for t in live) and not any(
                    t["verify"] == "PASS" or t["evidence"]["tests"] for t in done):
                add("fr-unverified", "its tasks are finished, with no tests written and no PASS verify record",
                    [t["id"] for t in done])
            at = times.get(r["line"], 0)
            later = [n for n, ts in since.get(fr, []) if at and ts > at]
            if later:
                add("fr-decided-since", "decided after its text last changed: decisions.md #%s" % ", #".join(later),
                    ["decisions.md #%s" % n for n in later])
            asked = [q for q in sorted(set(nxt.OQ_RE.findall(r["text"]))) if not nxt.oq_resolved(oqs, q)]
            if asked:
                add("fr-open-question", "names unanswered %s" % ", ".join(asked), asked)
        if r["list"] == "retired" and not findings:
            continue
        rows.append({"id": fr, "text": r["text"], "list": r["list"], "line": r["line"],
                     "tasks": [{"id": t["id"], "status": t["status"]} for t in nxt._sorted(named)],
                     "findings": findings,
                     "dismissed": sorted(k[1] for k in gone if k[0] == fr and gone[k] == fr_state(r))})
    return rows


def _title_key(title):
    return re.sub(r"\W+", " ", (title or "").lower()).strip()


def collect(project, old_days=OLD_DAYS, now=None):
    nxt, prog, par = _load("tw-next"), _load("tw-progress"), _load("tw-parallel")
    task, _config = nxt._load_helpers(project)
    tasks = nxt.load_tasks(project, task)
    if tasks is None:
        return None
    now = now or time.time()
    extra = prog.records(project, task)
    oqs = nxt.open_questions(project)
    eff = nxt.effective_priority(tasks)
    open_ids = [tid for tid, t in tasks.items() if t["status"] not in nxt.CLOSED]
    rc, out = _git(project, "status", "--porcelain", "--", "docs/tasks")
    dirty = {m.group(1) for m in re.finditer(r"docs/tasks/([^/\s]+)\.md$", out, re.M)} if rc == 0 else set()
    rc, out = _git(project, "rev-parse", "--is-shallow-repository")
    shallow = rc == 0 and out.strip() == "true"
    rows, remaining = [], []
    fus = {}
    for f in task.follow_ups(os.path.join(project, "docs", "tasks")) if hasattr(task, "follow_ups") else []:
        fus.setdefault(f["task"], []).append(f["text"])
    decided, gone = decision_rows(project), dismissed(project)
    frs_of = {tid: set(prog.FR_RE.findall((extra.get(tid) or {}).get("text", ""))) for tid in tasks}
    reqs = nxt.requirements(project)
    retired, known = nxt.retired_frs(project), _spec_ids(project) if reqs else set()
    for t in nxt._sorted(tasks.values()):
        tid = t["id"]
        e = extra.get(tid) or {}
        text = prog._read(os.path.join(project, "docs", "tasks", tid + ".md"))
        rec = task.parse(text)
        s = lambda k: rec.get(k).strip() if isinstance(rec.get(k), str) else ""  # noqa: E731
        last, last_ts, first_ts = record_history(project, tid)
        paths = sorted(par.seam_paths(t.get("seam")))
        findings = []
        add = lambda kind, detail, evidence=None: findings.append(  # noqa: E731
            {"kind": kind, "detail": detail, "evidence": evidence or []})
        if t["status"] == "DEFERRED":
            ab = s("absorbed_by")
            if ab and ab in tasks and tasks[ab]["status"] == "DONE":
                add("absorbed-done", "absorbed_by %s is DONE: check what is left against the current code "
                    "(close, or a new task for the remainder)" % ab, ["docs/tasks/%s.md" % ab])
            if t.get("dropped"):
                m = re.search(r"decisions\.md\s*#\s*(\d+)", t["dropped"])
                if not m or m.group(1) not in decided:
                    add("dropped-no-decision", "`dropped: %s` names no row of docs/decisions.md: dropping a "
                        "task is the owner's decision" % t["dropped"])
        if t["status"] in nxt.CLOSED:
            if findings:
                rows.append({"id": tid, "title": t["title"], "status": t["status"], "priority": t["priority"],
                             "age_days": None, "findings": findings})
            continue
        acc = acceptance(task, text)
        left = {"id": tid, "title": t["title"], "status": t["status"], "stage": t.get("stage_field") or "",
                "priority": t["priority"], "effective_priority": "P%d" % eff[tid][0] if eff[tid][0] < 9 else t["priority"],
                "acceptance_total": len(acc),
                "acceptance_open": [{"n": n, "text": x} for n, done, x in acc if not done],
                "follow_ups_open": fus.get(tid, []),
                "depends_open": [d for d in t["depends_on"] if (tasks.get(d) or {}).get("status") not in nxt.CLOSED],
                "depends_deferred": [d for d in t["depends_on"] if (tasks.get(d) or {}).get("status") == "DEFERRED"]}
        left["nothing_left"] = bool(acc) and not (left["acceptance_open"] or left["follow_ups_open"]
                                                  or left["depends_open"] or left["depends_deferred"])
        mine = [k for k in gone if k[0] == tid]
        now_state = state_of(project, tid, paths) if mine else None
        left["dismissed"] = sorted({k[1] for k in mine if gone[k] == now_state})
        remaining.append(left)
        if left["nothing_left"] and t["status"] in ("TODO", "ANALYSIS", "IN_PROGRESS", "BLOCKED"):
            add("nothing-left", "all %d Acceptance item(s) are checked, with no open follow-up or dependency, "
                "and the task is %s" % (len(acc), t["status"]))
        if left["depends_deferred"]:
            add("depends-on-deferred", "waits for %s, which is DEFERRED: it never gets ready"
                % ", ".join(left["depends_deferred"]), left["depends_deferred"])
        if t["status"] in ("TODO", "BLOCKED") and last:
            named = commits_naming(project, tid, last)
            if named:
                add("possibly-done", "%d commit(s) name %s after its record last changed" % (len(named), tid),
                    named[:5])
            if paths:
                touched = commits_touching(project, paths, last)
                if touched:
                    add("seam-changed", "%d commit(s) changed its seam after the record last changed"
                        % len(touched), touched[:5])
        context = task.section(text, "Context") if hasattr(task, "section") else ""
        named = _paths_in(context, line_refs_only=True) + [p for p in paths if "/" in p or "." in p]
        missing = [p for p in dict.fromkeys(named) if not os.path.exists(os.path.join(project, p))]
        if missing:
            add("missing-path", "named in Context or the seam, not in the tree: %s" % ", ".join(missing), missing)
        if t["status"] == "TODO" and not paths:
            add("no-seam", "no seam path: tw-sprint cannot compute overlaps until analysis")
        old = sorted(frs_of[tid] & retired)
        if old:
            add("names-retired-fr", "the owner retired %s: is the task still needed?" % ", ".join(old), old)
        strange = sorted(frs_of[tid] - known) if reqs else []
        if strange:
            add("names-unknown-fr", "no requirement or spec has %s" % ", ".join(strange), strange)
        bo = t["blocked_on"]
        if t["status"] == "BLOCKED" or bo:
            named = nxt.OQ_RE.findall(bo) + [x for x in re.findall(r"(?:%s)" % getattr(task, "TASK_ID", r"[A-Z][A-Z0-9]*-\d+"), bo)
                                              if x in tasks]
            deps_open = [d for d in t["depends_on"] if d in tasks and tasks[d]["status"] not in nxt.CLOSED]
            if named and not deps_open and all(
                    nxt.oq_resolved(oqs, x) if x.startswith("OQ-") else tasks[x]["status"] in nxt.CLOSED
                    for x in named):
                add("settled", "blocked_on names only what is answered or closed: %s" % ", ".join(named), named)
        rank, src, n = eff.get(tid, (9, None, 0))
        if src and rank < nxt.PRIO.get(t["priority"], 9):
            add("inherits-priority", "%s %s waits on it: worked as P%d, recorded as %s"
                % (tasks[src]["priority"], src, rank, t["priority"]), [src])
        age = 0 if tid in dirty else int((now - last_ts) // 86400) if last_ts else None
        if age is not None and age >= old_days and tid not in dirty:
            add("old", "the record has not changed for %d days" % age)
        if s("class") == "from-follow-up" and e.get("open_items", 0) > FOLLOW_UP_MAX:
            add("too-large", "%d open items, more than one chain takes (%d): split"
                % (e["open_items"], FOLLOW_UP_MAX))
        for o in open_ids:
            if o == tid:
                continue
            ot = tasks[o]
            same_title = _title_key(ot["title"]) and _title_key(ot["title"]) == _title_key(t["title"])
            oc = (extra.get(o) or {}).get("class", "")
            op = set(par.seam_paths(ot.get("seam")))
            same_class = s("class") and oc == s("class") and paths and op and par.overlap(set(paths), op)
            if same_title or same_class:
                add("duplicate", "%s: %s" % (o, "same title" if same_title else "same class, overlapping seam"), [o])
        rows.append({"id": tid, "title": t["title"], "status": t["status"], "priority": t["priority"],
                     "age_days": age, "created_days": int((now - first_ts) // 86400) if first_ts else None,
                     "findings": findings})

    # plan stages: what the records do not cover
    stages = []
    for sg in prog.stages_of(project):
        sel = [tid for tid in tasks if frs_of[tid] & set(sg["frs"]) and not (
            tasks[tid]["status"] == "DEFERRED" and tasks[tid].get("dropped"))]   # dropped work covers nothing
        done = [tid for tid in sel if tasks[tid]["status"] == "DONE"]
        covered = {f for tid in sel for f in frs_of[tid]}
        release = bool(RELEASE_RE.search("%s %s" % (sg["stage"], sg["done_when"])))
        f = []
        if not sel and (sg["frs"] or not sg.get("retired")):
            f.append({"kind": "release-stage-empty" if release else "stage-empty",
                      "detail": "no task names this stage's FR ids%s" % (
                          ": a release stage needs a task built from its Done when" if release else "")})
        missing = [x for x in sg["frs"] if x not in covered]
        if sel and missing:
            f.append({"kind": "frs-without-tasks", "detail": "no task names %s" % ", ".join(missing)})
        if done and NOT_STARTED_RE.search(sg["plan_status"] or ""):
            f.append({"kind": "plan-status-stale", "detail": "plan says '%s', %d task(s) are DONE"
                      % (sg["plan_status"], len(done))})
        stages.append({"stage": sg["stage"], "frs": sg["frs"], "release": release, "tasks": len(sel),
                       "open": len([x for x in sel if tasks[x]["status"] not in nxt.CLOSED]),
                       "done": len(done), "findings": f})
    milestone = []
    adapt, _err = prog.adaptation(project)
    ms = adapt.get("milestone") if isinstance(adapt.get("milestone"), dict) else None
    if ms and ms.get("stages") and stages:
        names = {sg["stage"] for sg in stages}
        for n in ms["stages"]:
            if str(n) not in names:
                milestone.append({"kind": "milestone-stage-missing",
                                  "detail": "milestone stage '%s' is not a stage in docs/plan.md" % n})

    counts = {}
    for r in rows:
        for x in r["findings"]:
            counts[x["kind"]] = counts.get(x["kind"], 0) + 1
    rfacts = requirement_facts(project, nxt, tasks, frs_of, oqs)
    for x in [y for sg in stages for y in sg["findings"]] + milestone + [y for r in rfacts or [] for y in r["findings"]]:
        counts[x["kind"]] = counts.get(x["kind"], 0) + 1
    return {"installed": True, "open": len(open_ids), "records": [r for r in rows if r["findings"]],
            "remaining": remaining, "requirements": rfacts,
            "stages": stages, "milestone": milestone, "counts": dict(sorted(counts.items())),
            "old_days": old_days,
            "warnings": ["shallow clone: record history is cut, so possibly-done, seam-changed and old are "
                         "incomplete - git fetch --unshallow"] if shallow else []}


def _ref_problem(project, tasks, ref):
    """Why a named commit, path or task id is no evidence; None when it exists."""
    ref = str(ref or "").strip().strip("`")
    if not ref:
        return "an empty reference"
    m = re.fullmatch(r"(?:docs/)?decisions\.md\s*#\s*(\d+)", ref)
    if m:
        return None if m.group(1) in decision_rows(project) else "no row %s in docs/decisions.md" % m.group(1)
    if re.fullmatch(r"FR-\d+", ref):
        return None if ref in (_load("tw-next").requirements(project) or {}) else "no requirement %s" % ref
    if re.fullmatch(r"[A-Z][A-Z0-9]*-\d+", ref):
        return None if ref in tasks else "no task %s" % ref
    if re.fullmatch(r"[0-9a-f]{7,40}", ref):
        if _git(project, "merge-base", "--is-ancestor", ref, "HEAD")[0] == 0:
            return None
        return "no commit %s on this branch" % ref
    m = re.fullmatch(r"(.+?)(?::(\d+)(?:-(\d+))?)?", ref)
    path = os.path.realpath(os.path.join(project, m.group(1)))
    if not path.startswith(os.path.realpath(project) + os.sep) or not os.path.exists(path):
        return "no path %s in the tree" % m.group(1)
    if m.group(2):
        try:
            count = len(open(path, encoding="utf-8", errors="replace").read().splitlines())
        except OSError:
            return "%s is not a file" % m.group(1)
        if not 1 <= int(m.group(3) or m.group(2)) <= count or int(m.group(2)) < 1:
            return "%s has %d line(s), not line %s" % (m.group(1), count, m.group(3) or m.group(2))
    return None


def check(project, proposals):
    """Which proposals may go to the owner: {"proposals", "refused", "dismissed"}; None without
    task records. Writes nothing."""
    data = collect(project)
    if data is None:
        return None
    nxt, prog, par = _load("tw-next"), _load("tw-progress"), _load("tw-parallel")
    task, _config = nxt._load_helpers(project)
    tasks = nxt.load_tasks(project, task)
    extra = prog.records(project, task)
    left = {r["id"]: r for r in data["remaining"]}
    frs_of = {tid: set(prog.FR_RE.findall((extra.get(tid) or {}).get("text", ""))) for tid in tasks}
    gone = dismissed(project)
    seen, kept, refused, quiet = {}, [], [], []
    for p in proposals:
        seen[str(p.get("id"))] = seen.get(str(p.get("id")), 0) + 1

    reqs = nxt.requirements(project) or {}
    is_fr = lambda x: bool(re.fullmatch(r"FR-\d+", x))  # noqa: E731

    def why_not(p):
        tid, action, target = p["id"], p["action"], p["target"]
        if is_fr(tid):
            if tid not in reqs:
                return "no requirement %s in section 4 of docs/requirements.md" % tid
            if reqs[tid]["list"] == "retired":
                return "%s is retired already" % tid
            if seen[tid] > 1:
                return "%d proposals for %s: one requirement, one proposal" % (seen[tid], tid)
            if action not in FR_ACTIONS:
                return "unknown action %r for a requirement (%s)" % (action, " | ".join(FR_ACTIONS))
            if action == "after-release" and reqs[tid]["list"] == "after":
                return "%s is after the release already" % tid
            bad = [b for b in (_ref_problem(project, tasks, e.get("ref") if isinstance(e, dict) else e)
                               for e in p["evidence"]) if b]
            return "evidence: " + bad[0] if bad else None
        if tid not in tasks:
            return "no task %s" % tid
        if tid not in left:
            return "%s is %s already" % (tid, tasks[tid]["status"])
        if seen[tid] > 1:
            return "%d proposals for %s: one task, one proposal" % (seen[tid], tid)
        if action not in ACTIONS:
            return "unknown action %r (%s)" % (action, " | ".join(ACTIONS))
        if action in ("absorbed", "duplicate"):
            if target == tid or target not in tasks:
                return "target %s is %s" % (target or "-", "the task itself" if target == tid else "no task")
            if tasks[target]["status"] == "DEFERRED":
                return "target %s is DEFERRED: nobody works on it" % target
        if action == "priority" and p.get("priority") not in nxt.PRIO:
            return "priority %r is not P0..P3" % p.get("priority")
        for e in p["evidence"]:
            bad = _ref_problem(project, tasks, e.get("ref") if isinstance(e, dict) else e)
            if bad:
                return "evidence: " + bad
        return None

    for raw in proposals:
        p = {"id": str(raw.get("id") or ""), "action": str(raw.get("action") or "").strip().lower(),
             "target": str(raw.get("target") or "").strip(), "reason": str(raw.get("reason") or "").strip(),
             "evidence": raw.get("evidence") if isinstance(raw.get("evidence"), list) else []}
        if raw.get("priority"):
            p["priority"] = str(raw["priority"]).strip().upper()
        why = why_not(p)
        if why:
            refused.append(dict(p, why=why))
        else:
            kept.append(p)
    # a loop: each task handed to another one until the first comes back
    edge = {tid: e.get("absorbed_by") for tid, e in extra.items() if e.get("absorbed_by")}
    edge.update({p["id"]: p["target"] for p in kept if p["action"] in ("absorbed", "duplicate")})

    def loops(tid):
        path, x = set(), tid
        while x in edge and x not in path:
            path.add(x)
            x = edge[x]
        return x in path
    out = []
    for p in kept:
        tid = p["id"]
        if is_fr(tid):
            if p["action"] in ("retire", "after-release") and not p["evidence"]:
                p.update(note="proposed as %s, but nothing on record says so" % p["action"], action="ask")
            state = fr_state(reqs[tid])
            if gone.get((tid, p["action"], p["target"])) == state:
                quiet.append(p)
                continue
            line = {"task": tid, "action": p["action"], "state": state}
            if p["target"]:
                line["target"] = p["target"]
            p.update(title=reqs[tid]["text"], status=reqs[tid]["list"] or "first release", second_check=False,
                     dependents=[x["id"] for x in data["remaining"] if tid in frs_of[x["id"]]],
                     follow_ups_open=[], dismiss_line=json.dumps(line, sort_keys=True))
            out.append(p)
            continue
        if p["action"] in ("absorbed", "duplicate") and loops(tid):
            refused.append(dict(p, why="a loop: %s -> %s comes back to itself" % (tid, p["target"])))
            continue
        r = left[tid]
        if p["action"] in ("done", "narrow"):
            proven = {e.get("item") for e in p["evidence"] if isinstance(e, dict)}
            missing = [n for n in range(1, r["acceptance_total"] + 1) if n not in proven]
            p["items_left"] = missing
            if p["action"] == "done" and not r["acceptance_total"]:
                p.update(action="ask", note="proposed as done, but the record has no Acceptance to prove")
            elif p["action"] == "done" and missing:
                p.update(action="narrow", note="proposed as done, but no evidence for item(s) %s"
                         % ", ".join(map(str, missing)))
        key = (tid, p["action"], p["target"])
        state = state_of(project, tid, par.seam_paths(tasks[tid].get("seam")))
        if gone.get(key) == state:
            quiet.append(p)
            continue
        line = {"task": tid, "action": p["action"], "state": state}
        if p["target"]:
            line["target"] = p["target"]
        p.update(title=r["title"], status=r["status"], second_check=p["action"] in SECOND_CHECK,
                 dependents=[x["id"] for x in data["remaining"] if tid in tasks[x["id"]]["depends_on"]],
                 follow_ups_open=r["follow_ups_open"], dismiss_line=json.dumps(line, sort_keys=True))
        out.append(p)
    return {"proposals": out, "refused": refused, "dismissed": quiet, "dismissed_file": DISMISSED}


def show_check(res):
    for p in res["proposals"]:
        print("  %s %s%s%s%s" % (p["id"], p["action"], " " + p["target"] if p["target"] else "",
                                 " (second check)" if p["second_check"] else "",
                                 "; waits for it: " + ", ".join(p["dependents"]) if p["dependents"] else ""))
        if p.get("note"):
            print("    %s" % p["note"])
    for p in res["refused"]:
        print("  refused %s %s: %s" % (p["id"] or "-", p["action"] or "-", p["why"]))
    for p in res["dismissed"]:
        print("  dismissed before %s %s" % (p["id"], p["action"]))


def show(data):
    print("open tasks: %d; findings: %s" % (data["open"], ", ".join(
        "%s %d" % kv for kv in data["counts"].items()) or "none"))
    for w in data["warnings"]:
        print("warning: %s" % w)
    # no-seam is on most TODO records before analysis: a count, not a line each
    no_seam = [r["id"] for r in data["records"] if any(f["kind"] == "no-seam" for f in r["findings"])]
    for r in data["records"]:
        shown = [f for f in r["findings"] if f["kind"] != "no-seam"]
        if not shown:
            continue
        print("  %s %s %s %s" % (r["id"], r["priority"], r["status"], r["title"]))
        for f in shown:
            print("    %s: %s" % (f["kind"], f["detail"]))
    if no_seam:
        print("  no seam path (overlaps unknown until analysis): %s" % ", ".join(no_seam))
    for sg in data["stages"]:
        if sg["findings"]:
            print("  stage %s (%d task(s), %d open)" % (sg["stage"], sg["tasks"], sg["open"]))
            for f in sg["findings"]:
                print("    %s: %s" % (f["kind"], f["detail"]))
    if data["requirements"] is None:
        print("  no docs/requirements.md: requirements not checked")
    for r in data["requirements"] or []:
        for f in r["findings"]:
            print("  %s %s: %s" % (r["id"], f["kind"], f["detail"]))
    for f in data["milestone"]:
        print("  %s: %s" % (f["kind"], f["detail"]))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--project", default=os.getcwd())
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--old-days", type=int, default=OLD_DAYS)
    ap.add_argument("--check", metavar="FILE", help="check a JSON list of proposals (- = stdin)")
    a = ap.parse_args(argv)
    if a.check:
        try:
            raw = sys.stdin.read() if a.check == "-" else open(a.check, encoding="utf-8").read()
            proposals = json.loads(raw)
        except (OSError, ValueError) as e:
            print("tw-groom: cannot read the proposals: %s" % e, file=sys.stderr)
            return 2
        if not isinstance(proposals, list) or not all(isinstance(p, dict) for p in proposals):
            print("tw-groom: the proposals are a JSON list of objects", file=sys.stderr)
            return 2
        res = check(os.path.abspath(a.project), proposals)
        if res is None:
            print("tw-groom: no docs/tasks here", file=sys.stderr)
            return 2
        print(json.dumps(res, ensure_ascii=False, indent=2)) if a.json else show_check(res)
        return 0
    data = collect(os.path.abspath(a.project), a.old_days)
    if data is None:
        print("tw-groom: no docs/tasks here", file=sys.stderr)
        return 2
    print(json.dumps(data, ensure_ascii=False, indent=2)) if a.json else show(data)
    return 0


if __name__ == "__main__":
    sys.exit(main())
