#!/usr/bin/env python3
"""tw-ready.py - may the autonomous contour take this task: is there enough in its record to
finish it without a question (stdlib only).

  python3 tw-ready.py check  [ID ...] [--project P] [--json]   what each open task still lacks
  python3 tw-ready.py record ID --questions FILE|-             the dry run found these questions; each is answered
  python3 tw-ready.py record ID                                change_kind docs | dependency: the facts are enough
  python3 tw-ready.py record ID --approved [--questions ...]   the owner approved the analysis (analyze.where: local)
  python3 tw-ready.py record ID --anyway                       the owner starts it although it is not ready

`check` reads facts: Acceptance, a failure branch, surface, unanswered OQ-NN. `record` writes
docs/tasks/<ID>.ready.json, committed with the task: the hash of what the check read, so a
changed record needs a new one. The queue (tw-sprint.py issues --start) and the router, before
the first stage of a chain, both ask here. --questions takes JSON:

  {"questions": [{"stage": "implement", "question": "...", "answer": "...", "where": "Acceptance"}]}

An empty list says the dry run found nothing to ask. `where` is where a later stage reads the
answer: a section of the record, `analysis`, or `decisions.md #N`. --approved and --anyway need
the person's own answer (AskUserQuestion naming the task, kept by owner-answer.sh): "Approve
analysis", "Start anyway". Outside Claude Code the person at the terminal is the owner.
"""
import argparse
import datetime
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HERE)
FACTS_ONLY = ("docs", "dependency")      # the script's facts are enough, no dry run
FIELDS = ("id", "title", "type", "change_kind", "depends_on", "surface", "deploys", "design_ref")
SECTIONS = ("Context", "Acceptance", "Rollback")
ASSUMPTIONS = re.compile(r"(?im)^###\s+assumptions\b")
APPROVE = ("Approve analysis", "Rework analysis")
ANYWAY = ("Start anyway", "Prepare it first")
WHERE = ("context", "acceptance", "autonomy", "rollback", "analysis")


_loaded = {}


def _mod(path, name):
    if path in _loaded:
        return _loaded[path]
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    _loaded[path] = mod
    return mod


def _task():
    return _mod(os.path.join(KIT, "template", "scripts", "hooks", "_task.py"), "tw_ready_task")


def _script(name):
    return _mod(os.path.join(HERE, name + ".py"), name.replace("-", "_") + "_r")


def ready_path(tid):
    return "docs/tasks/%s.ready.json" % tid


def _hash(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False).encode("utf-8")).hexdigest()


def digest(task, text):
    """Hash of what decides the work: not the status, the stages' own sections or the assumptions."""
    rec = task.parse(text)
    norm = lambda s: "\n".join(l.rstrip() for l in s.strip().splitlines())  # noqa: E731
    autonomy = ASSUMPTIONS.split(task.section(text, "Autonomy"))[0]
    return _hash([[rec.get(k) for k in FIELDS], [norm(task.section(text, s)) for s in SECTIONS], norm(autonomy)])


def analysis_digest(task, text):
    return _hash(task.parse(text).get("analysis"))


def _filled(line):
    """A checkbox line that says something: not a placeholder of the template."""
    m = re.match(r"^\s*[-*]\s*\[[ xX]\]\s*(.+)$", line)
    return m.group(1).strip() if m and not re.search(r"<[a-z][^<>`]*>", m.group(1)) else ""


def gaps(project, text, oqs=None):
    """What a script can see is missing, as sentences for the owner."""
    task = _task()
    rec = task.parse(text)
    s = lambda k: rec.get(k).strip() if isinstance(rec.get(k), str) else ""  # noqa: E731
    out = []
    items = [x for x in map(_filled, task.section(text, "Acceptance").splitlines()) if x]
    if not items:
        out.append("Acceptance has no criterion")
    kind = s("change_kind").lower() or "behaviour"
    if items and kind == "behaviour" and not any(re.search(r"(?i)failure branch", x) for x in items):
        out.append("Acceptance has no `Failure branch:` line")
    if not s("surface"):
        out.append("`surface` is empty: verify does not know what to check")
    if s("blocked_on"):
        out.append("blocked_on: %s" % s("blocked_on"))
    nxt = _script("tw-next")
    oqs = nxt.open_questions(project) if oqs is None else oqs
    asked = sorted({q for line in task.body(text).splitlines() if not re.search(r"(?i)non-blocking", line)
                    for q in nxt.OQ_RE.findall(line)} | set(nxt.OQ_RE.findall(s("blocked_on"))))
    open_ = [q for q in asked if not nxt.oq_resolved(oqs, q)]
    if open_:
        out.append("unanswered %s" % ", ".join(open_))
    return out


def load(project, tid):
    try:
        with open(os.path.join(project, ready_path(tid)), encoding="utf-8") as fh:
            d = json.load(fh)
        return d if isinstance(d, dict) else None
    except (OSError, ValueError):
        return None


def _blobs(project, paths):
    out = {}
    for p in sorted(paths):
        r = subprocess.run(["git", "-C", project, "rev-parse", "-q", "--verify", "HEAD:" + p],
                           capture_output=True, text=True)
        if r.returncode == 0:
            out[p] = r.stdout.strip()
    return out


def cited(task, text):
    """Files the analysis names in its evidence and seam."""
    a = task.parse(text).get("analysis")
    if not isinstance(a, dict):
        return set()
    return {m for k in ("evidence", "seam") for m in
            re.findall(r"[\w.\-]+(?:/[\w.\-]+)*\.[A-Za-z]\w*", str(a.get(k) or ""))}


def _kind(task, text):
    v = task.parse(text).get("change_kind")
    return v.strip().lower() if isinstance(v, str) else ""


def problems(project, tid, text, local=False, oqs=None, entry=True):
    """Why a chain may not start on the task ([] = it may). `local`: analysis only with a
    person, so the approved analysis is part of being ready. `entry` False: a task already in
    work, sent back to its tests; only the approval of its analysis is looked at."""
    task = _task()
    d = load(project, tid)
    same = bool(d) and d.get("record") == digest(task, text)
    if d and d.get("anyway") and (same or not entry):
        return []
    out = []
    if entry:
        out = gaps(project, text, oqs)
        if not d:
            out.append("no readiness check")
        elif not same:
            out.append("the record changed after its readiness check")
        elif not d.get("dry_run") and _kind(task, text) not in FACTS_ONLY:
            out.append("no dry run over the stages")
    if local:
        if task.analysis_missing(task.parse(text)):
            out.append("the analysis is not done: /teamwright:analyze %s with the owner" % tid)
        elif _kind(task, text) not in FACTS_ONLY:
            if not d or not d.get("approved"):
                out.append("the owner has not approved the analysis")
            elif d["approved"] != analysis_digest(task, text):
                out.append("the analysis changed after the owner approved it")
            elif entry:
                now = _blobs(project, d.get("files") or {})
                moved = sorted(p for p, b in (d.get("files") or {}).items() if now.get(p) != b)
                if moved:
                    out.append("files the approved analysis cites changed: %s" % ", ".join(moved[:5]))
    return out


def is_local(proc):
    return ((proc.get("stages") or {}).get("analyze") or {}).get("where") == "local"


def before_tests(t):
    """No stage has written a test for it yet: a chain would start here."""
    return t["status"] in ("TODO", "ANALYSIS") or \
        t["status"] == "IN_PROGRESS" and not (t.get("evidence") or {}).get("tests")


def owner_said(project, tid, choice, since):
    """The person's last answer about this choice for the task is the first option, given after `since`."""
    if not os.environ.get("CLAUDECODE"):
        return True
    yes, no = choice
    last = None
    try:
        with open(os.path.join(project, ".teamwright", "sessions", "owner-answers.jsonl"), encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return False
    for line in lines:
        try:
            r = json.loads(line)
        except ValueError:
            continue
        m = re.match(r"^\W*(%s|%s)\b" % (yes, no), str(r.get("answer") or ""), re.I) if isinstance(r, dict) else None
        if m and tid in (r.get("tasks") or []):
            last = (m.group(1).lower(), str(r.get("ts") or ""))
    if not last or last[0] != yes.lower():
        return False
    try:
        at = datetime.datetime.fromisoformat(last[1].replace("Z", "+00:00"))
        at = at if at.tzinfo else at.replace(tzinfo=datetime.timezone.utc)
    except ValueError:
        return False
    return at.timestamp() >= int(since)


def _where_ok(project, task, text, where):
    where = str(where or "").strip()
    m = re.search(r"decisions\.md\s*#(\d+)", where)
    if m:
        try:
            with open(os.path.join(project, "docs", "decisions.md"), encoding="utf-8") as fh:
                return bool(re.search(r"(?m)^\|\s*#?%s\s*\|" % m.group(1), fh.read()))
        except OSError:
            return False
    name = where.lstrip("# ").lower()
    if name not in WHERE:
        return False
    return name == "analysis" or bool(task.section(text, name).strip())


def record(project, tid, questions=None, approved=False, anyway=False):
    """(0, path) written, or (1, [why not])."""
    task = _task()
    path = os.path.join(project, "docs", "tasks", tid + ".md")
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            text = fh.read()
    except OSError:
        return 1, ["%s: no such task" % tid]
    changed = os.path.getmtime(path)
    why = []
    d = {"task": tid, "record": digest(task, text), "dry_run": questions is not None, "questions": []}
    if anyway:
        if not owner_said(project, tid, ANYWAY, changed):
            return 1, ['ask the owner first: AskUserQuestion naming %s, options "%s" and "%s"; the answer '
                       "must be newer than the record" % ((tid,) + ANYWAY)]
        d["anyway"], d["lacks"] = True, gaps(project, text)
    else:
        why = gaps(project, text)
        if questions is None and _kind(task, text) not in FACTS_ONLY:
            why.append("a dry run is needed: --questions (an empty list when nothing is open)")
        for q in questions or []:
            name = str(q.get("question") or "").strip() if isinstance(q, dict) else ""
            if not name:
                why.append("a question without text")
            elif not str(q.get("answer") or "").strip():
                why.append("unanswered: %s" % name)
            elif not _where_ok(project, task, text, q.get("where")):
                why.append("the answer is not where a stage reads it (`where`: %s): %s" % (q.get("where") or "empty", name))
            else:
                d["questions"].append({k: str(q.get(k) or "") for k in ("stage", "question", "answer", "where")})
    if approved:
        if task.analysis_missing(task.parse(text)):
            why.append("the analysis is not complete")
        elif not owner_said(project, tid, APPROVE, changed):
            why.append('ask the owner first: AskUserQuestion naming %s, options "%s" and "%s"; the answer must be '
                       "newer than the record" % ((tid,) + APPROVE))
        d["approved"] = analysis_digest(task, text)
        d["files"] = _blobs(project, cited(task, text))
    if why:
        return 1, why
    d["checked"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    out = ready_path(tid)
    with open(os.path.join(project, out), "w", encoding="utf-8") as fh:
        json.dump(d, fh, ensure_ascii=False, indent=2, sort_keys=True)
        fh.write("\n")
    return 0, out


def committed(project, tid):
    """The record and its check are in HEAD as they are here: the chain sees only commits."""
    paths = ["docs/tasks/%s.md" % tid, ready_path(tid)]
    r = subprocess.run(["git", "-C", project, "status", "--porcelain", "--untracked-files=all", "--"] + paths,
                       capture_output=True, text=True)
    return r.returncode == 0 and not r.stdout.strip()


def collect(project, ids=None):
    """{id: [why not]} for open tasks a chain would start on."""
    nxt = _script("tw-next")
    helper, _ = nxt._load_helpers(project)
    tasks = nxt.load_tasks(project, helper)
    if tasks is None:
        return None
    kc = nxt.kit_config()
    local, oqs = is_local(kc.read_process(os.path.join(project, kc.CONFIG))), nxt.open_questions(project)
    out = {}
    for tid in ids or [t["id"] for t in nxt._sorted(tasks.values()) if before_tests(t)]:
        if tid not in tasks:
            out[tid] = ["no such task"]
            continue
        with open(os.path.join(project, "docs", "tasks", tid + ".md"), encoding="utf-8", errors="replace") as fh:
            out[tid] = problems(project, tid, fh.read(), local, oqs, before_tests(tasks[tid]))
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("cmd", choices=("check", "record"))
    ap.add_argument("ids", nargs="*")
    ap.add_argument("--project", default=os.getcwd())
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--questions", metavar="FILE", help="record: the dry run's questions with answers, JSON (- = stdin)")
    ap.add_argument("--approved", action="store_true", help="record: the owner approved the analysis")
    ap.add_argument("--anyway", action="store_true", help="record: the owner starts a task that is not ready")
    a = ap.parse_args(argv)
    project = os.path.abspath(a.project)
    if a.cmd == "check":
        res = collect(project, a.ids)
        if res is None:
            print("tw-ready: no docs/tasks here", file=sys.stderr)
            return 2
        if a.json:
            print(json.dumps(res, ensure_ascii=False, indent=2))
        else:
            for tid, why in res.items():
                print("%s: %s" % (tid, "; ".join(why) or "ready"))
        return 1 if any(res.values()) else 0
    if len(a.ids) != 1:
        ap.error("record: name one task")
    questions = None
    if a.questions:
        try:
            if a.questions == "-":
                raw = json.load(sys.stdin)
            else:
                with open(a.questions, encoding="utf-8") as fh:
                    raw = json.load(fh)
            questions = raw["questions"]
            if not isinstance(questions, list):
                raise ValueError("`questions` is not a list")
        except (OSError, ValueError, KeyError, TypeError) as e:
            print("tw-ready: --questions: %s" % e, file=sys.stderr)
            return 2
    rc, out = record(project, a.ids[0], questions, a.approved, a.anyway)
    if rc:
        for w in out:
            print("tw-ready: %s: %s" % (a.ids[0], w), file=sys.stderr)
    else:
        print("%s: ready, recorded in %s (commit it with the record)" % (a.ids[0], out))
    return rc


if __name__ == "__main__":
    sys.exit(main())
