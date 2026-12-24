"""tw-features.py - the spec tool's task lists as a work source (module of tw-progress.py and
tw-next.py, stdlib only, read-only; no command line).

.teamwright/progress.json names them:
  {"sources": [{"kind": "spec-kit", "glob": "specs/*/tasks.md"}]}
Each matching file is one feature, named after its directory. Spec Kit numbers its tasks from
T001 in every feature, so an item's id here is `<feature>:T033`.

A task record belongs to a feature through `feature:` (the directory name, or its number when
only one feature has it), else through a `design_ref` into the feature's directory. A record
whose `design_ref` also names items (`specs/001-login/tasks.md#T033`) stands for them: such an
item is not counted a second time.

A feature's milestone is every item up to the end of the last phase whose heading says MVP
(Spec Kit marks it so): the setup phases before it are needed for it too.
"""
import glob
import json
import os
import re

ITEM = re.compile(r"^\s*[-*]\s+\[([ xX])\]\s+\**(T\d+)\**\b[:.]?\s*(.*)$")
KINDS = ("spec-kit",)


def _read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            return fh.read()
    except OSError:
        return ""


def parse_spec_kit(text):
    """[{id, done, text, milestone}] of a Spec Kit tasks.md."""
    items, last_mvp, seen = [], 0, set()
    in_mvp = False
    for line in text.splitlines():
        h = re.match(r"^(#{1,6})\s+(.*)$", line)
        if h:
            in_mvp = bool(re.search(r"\bMVP\b", h.group(2)))
            continue
        m = ITEM.match(line)
        if not m or m.group(2) in seen:
            continue
        seen.add(m.group(2))
        items.append({"id": m.group(2), "done": m.group(1) != " ", "text": m.group(3)})
        if in_mvp:
            last_mvp = len(items)
    for n, it in enumerate(items):
        it["milestone"] = n < last_mvp
    return items


def load(project):
    """([{name, dir, items}], errors) of the configured sources; ([], []) without any."""
    try:
        cfg = json.loads(_read(os.path.join(project, ".teamwright", "progress.json")) or "{}")
    except ValueError:
        return [], []   # reported by tw-progress.py
    sources = cfg.get("sources") if isinstance(cfg, dict) else None
    if not sources:
        return [], []
    root = os.path.realpath(project)
    found, errors = {}, []
    for s in sources if isinstance(sources, list) else [sources]:
        kind, pattern = (s.get("kind"), s.get("glob")) if isinstance(s, dict) else (None, None)
        if kind not in KINDS or not isinstance(pattern, str) or not pattern:
            errors.append("progress.json: a source needs `kind` (%s) and `glob`" % " | ".join(KINDS))
            continue
        hits = [p for p in sorted(glob.glob(os.path.join(root, pattern), recursive=True))
                if os.path.realpath(p).startswith(root + os.sep) and os.path.isfile(p)]
        if not hits:
            errors.append("progress.json: no file matches %s" % pattern)
        for p in hits:
            d = os.path.relpath(os.path.dirname(os.path.realpath(p)), root)
            found[d] = parse_spec_kit(_read(p))
    names = [os.path.basename(d) for d in found]
    return [{"name": os.path.basename(d) if names.count(os.path.basename(d)) == 1 else d, "dir": d, "items": items}
            for d, items in found.items()], errors


def feature_of(rec, features):
    """(feature name or None, item ids the record stands for, problem or None)."""
    want, ref = rec.get("feature") or "", rec.get("design_ref") or ""
    by_ref = next((f for f in features if re.search(r"(^|[\s(\[\"'/])" + re.escape(f["dir"]) + r"(/|$|[\s)#])", ref)), None)
    feat, problem = by_ref, None
    if want:
        hit = [f for f in features if want in (f["name"], f["dir"])] or \
              [f for f in features if re.match(re.escape(want) + r"[-_]", f["name"])]
        if len(hit) == 1:
            feat = hit[0]
        else:
            problem = "`feature: %s` names %s" % (want, "several features" if hit else "no feature of the spec tool")
    if not feat:
        return None, [], problem
    # items named in a reference into another feature are not this feature's
    ids = set(re.findall(r"\bT\d+\b", ref)) if by_ref in (None, feat) else set()
    return feat["name"], [i["id"] for i in feat["items"] if i["id"] in ids], problem


def unlinked_warnings(tasks, features, seam_paths):
    """Open records with no feature whose seam names a file that one feature's items name."""
    files = {f["name"]: set().union(*(seam_paths(i["text"]) for i in f["items"])) if f["items"] else set()
             for f in features}
    out = []
    for t in tasks:
        name, _, problem = feature_of(t, features)
        if problem:
            out.append("%s: %s" % (t["id"], problem))
        elif not name:
            seam = {p for p in seam_paths(t.get("seam")) if "/" in p}
            hit = sorted(n for n, paths in files.items() if seam & paths)
            if hit:
                out.append("%s touches files of feature %s but names no feature: set `feature:` or `design_ref`"
                           % (t["id"], ", ".join(hit)))
    return out
