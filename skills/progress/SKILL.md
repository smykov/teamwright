---
name: progress
description: Progress report for the owner — tasks done by sprint, plan stage, milestone and area in percent, what is in flight, the next tasks, what waits for the owner, risks and git state. With --adapt, studies how this repository keeps and counts its work (an existing progress command, the spec tool's task lists, areas, the milestone) and writes the project's adaptation. With --sprint, only the open tasks of the active sprint and what blocks each. With --html, one visual page for the owner (forecast, signals, decisions, charts). Use when the owner asks for status, progress, what is done and what is left.
argument-hint: "[--sprint] [--html [FILE]] [--gate] [--adapt]"
allowed-tools: Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-progress.py" *) Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-install.py" check-commands *) Bash(git status *) Bash(git log *) Bash(git fetch *)
---

# /teamwright:progress

Arguments: `$ARGUMENTS`. Without `--adapt` the command is read-only. `--sprint` gives only the section **Left in the active sprint** (pass `--sprint` to the script too). `--html` writes the page (section 4) instead of the report. `--gate` also runs every configured command (about a minute or more). `--adapt` runs the adaptation below and then the report.

The report is for the owner, in the language of `language` in `.teamwright/config.yml` (or the language the owner writes in). **Every number comes from the script and the commands below** — never from the session's memory or an estimate.

## 1. Data

```bash
git fetch -q; python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-progress.py" --json
```

(no remote or no network → skip the fetch and say "not fetched"). The JSON:

- `installed: false` → teamwright is not set up here; suggest `/teamwright:adopt` or `/teamwright:init` and stop.
- `total`, `by_status`, `by_sprint` (goal, `active`, `closed`, `pending_forks`), `by_area`, `by_stage` (tasks matched to a `docs/plan.md` stage by the FR-NN they or their spec name, or by the task ids in its Scope; `frs_without_tasks`; `frs_by_spec`: reached only through a spec, so say "linked through a spec", not "done"), `current_stage`, `milestone` (from the adaptation);
- `overall` (`all`, `records`, `spec_tool`; null without `sources` in the adaptation — then `total` counts records only) and `by_feature` — per feature of the spec tool: the total, `records`, `spec_tool` (items without a record), its `milestone`, `open_items`, `out_of_step` (the list and the record disagree); the row with `feature: null` holds the records of no feature;
- `active_sprint` — what is left in the active sprint (`null` without a sprint file): `count`, `open_tasks` in the sprint file's order (`id`, `title`, `status`, `priority`, `in_work`, `in_sprint_file`, `blocked_on`, `waits_for`, `overlaps`, `absorbed_by`, `issue`, `pull_request`, `branch_status` — branch and status when the task's own unmerged branch says something else, and `problems` — the facts in its way, each with a `kind` and a `text`; empty = no blockers), `no_record` (ids in the file without a record), `branch_only` (tasks of the sprint whose record exists only on an unmerged `task/<ID>` or `tw/<ID>` branch), `branches_skipped` (older task branches not read), `github_applicable`, `github_checked`;
- `next`, `ready`, `in_flight` — from the router (`tw-next.py`), the same answer `/teamwright:flow` gives;
- `release` — the first release when `process.release` sets a checklist or a deadline (null otherwise): `day`, `deadline_days`, `start`, `released` (the date of the tag `release/first`), `fr` (`total` of section 4 without its `After release` list, `done` = named only by `DONE` tasks), `open_tasks`, `prep` (`docs/day0.md`: `total`, `done`, `open`), `scope_cut`;
- `owner` — `decisions` (BLOCKED, ESCALATE, NEEDS_OWNER, unpushed commits, a dirty tree), `open_questions`, `pending_forks`;
- `follow_ups` — open review findings below the blocking threshold (unchecked lines in `docs/tasks/<ID>.follow-ups/`, and in older `review-follow-up` tasks); `needs_task` — those at Medium or higher with no task;
- `risks` — `verify_fail`, `open_rca`, `recurrences`, `two_plus_review_rounds`, `warnings`;
- `unassigned` — tasks no area matched; `analysed: false` means no `analysis.seam` yet, so the area is not known before analysis;
- `extra` — the project's own reader (`extra_command` in the adaptation), `errors`, `git`.

Percentages count `DONE` tasks; `DEFERRED` tasks are left out (their scope moved to the rca task). Say this once under the first table.

`.teamwright/progress.md` exists (`adaptation_notes: true`) → read it and follow it: it says what this project adds to the report. `adapted: false` and the owner asks for something the generic report lacks → offer `--adapt`.

With `--gate`: `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-install.py" check-commands` in the foreground; report pass / fail / not runnable per area. Without it write "gate not run".

## 2. Report — in this order

1. **One line**: `done N / M (P %)`, the milestone `n / m (p %)` if there is one, and with `release` (not null): `first release: day <day> of <deadline_days> · FR <done>/<total> · <open_tasks> open tasks` (released → `released on <released>`; with `prep`, `day 0: <done>/<total>`); `scope_cut: true` → a second line, "past 60 % of the time with under 60 % of the FR done: `/teamwright:flow` proposes what moves after the release", the current stage, the branch and the last commit. Uncommitted files, unpushed commits, a branch behind its remote or a pause — say it here.
2. **By area** — table "Area | Done | Left | %", last row "Total". Unassigned tasks: one line — how many are not analysed yet, and which analysed ones match no area (fix: name the area's directory in `analysis.seam`, or a rule in the adaptation) — never distribute them by eye.
   **By feature** (`overall` not null) — table "Feature | Done | Records | Spec items | MVP | %", the records of no feature as the last row, and one line: "`all` = `records` + `spec_tool`: items without a record". A feature's MVP is that feature's, never the project's. `out_of_step` → name the items: the list or the record was not updated.
3. **By sprint** — "Sprint | Goal | Done | Closed". **By stage** — "Stage | Done | Target | FR without tasks". An FR with no task means the stage's scope is not planned yet: its percentage overstates progress — say so.
   **Left in the active sprint** (`active_sprint`; `null` → omit it) — right after By sprint. First line: how many tasks are open (`count`). Then one numbered line per open task:

   ```
   **In progress**
   1. **T-012: <short title>.** `IN_PROGRESS`. <what stands in the way>

   **<a group by meaning, e.g. checks and infrastructure>**
   2. **T-020: <short title>.** `TODO`. Same files as T-021, so one after the other.
   3. **T-022: <short title>.** `TODO`. No blockers.

   **Not in this list**
   - T-009: `DEFERRED`, continued by T-022.
   ```

   - Four facts a line: id, title, status, problems. The title is a short plain phrase in the report's language, not the record's full title; the status is the record's own value. The problems are all of `problems`, in plain words; an empty list → "No blockers", never an empty field. Add no problem the script did not find.
   - Tasks with `in_work: true` come first, then groups by meaning — yours to name; inside a group keep the order of `open_tasks`. Numbering runs through all groups, so the last number equals `count`.
   - `in_sprint_file: false` → numbered like the others, with "not in the sprint file" on its line.
   - `branch_status` → show both statuses: "`TODO` here, `NEEDS_REVIEW` on `task/T-012`".
   - "Not in this list", unnumbered: `DEFERRED` tasks with `absorbed_by` or `dropped`, `branch_only` tasks with their branch, and `no_record` ids.
   - `branches_skipped` above 0 → one line: that many older task branches were not read.
   - `github_applicable: true` with `github_checked: false` → one line: chains and pull requests were not checked.
4. **Milestone** (if adapted) — the same per area, then the open task count and the stages it still needs, with their "Done when".
5. **Now and next** — `in_flight`, then `next` and the first `ready` tasks with the router's reason.
6. **Needs the owner** — `owner.decisions`, `open_questions`, `pending_forks`; when `next` itself waits for the owner, say it plainly: "the next step waits for you — …". To see what each one unblocks and answer them: `/teamwright:blockers`.
7. **Autonomous queue** (`github`) — Issues labelled `teamwright` by `state`: running, queued, then stalled, failed, stopped, finished, with links; pull requests from `task/T-NNN` waiting for the owner; `unlabelled` Issues named after a task, which no chain will take. `checked: false` with `applicable: true` → write "GitHub not checked" and the reason, never "empty". Not `applicable` → omit the section.
8. **Risks** — `risks` and `errors`; open follow-ups when they grow sprint over sprint. Nothing → omit the section.
9. **Extra** — what `.teamwright/progress.md` asks for, from `extra`.

Short: tables with one sentence each, no session history.

## 3. Adaptation (`--adapt`; also step "Progress report" of adopt and init)

Goal: the report counts this repository's work the way the repository keeps it. Look before writing:

1. **An existing progress command** — `.claude/skills/*/SKILL.md`, `.claude/commands/*.md`, `scripts/`, Makefile targets whose name or description says progress, status, dashboard, report. Read it and its script whole: which sources it reads, how it maps work to modules, what it calls the milestone (MVP, release), what it reports that the generic report does not (owner actions from `docs/decisions.md`, batches, gate results).
2. **Where the work lives** (Spec Kit lists go into `sources`, see below) — `docs/tasks/` records; the spec tool's task lists (`specs/*/tasks.md`, `openspec/changes/*/tasks.md`) and whether their items already have records (`design_ref`); `TODO.md`, `docs/plan.md`, `docs/sprints/`; an issue tracker named in the docs. Count each source and compare.
3. **Areas** — run the script, look at `unassigned` and at a sample of tasks per area. Wrong or missing → the cheapest fix first: a directory in the seam (task records belong to their owner), then `area_rules`, then per-task `areas`.
4. **Milestone** — the release-1 scope in `docs/requirements.md` / `docs/plan.md`, or the existing command's MVP definition, as a list of plan stages.

Then propose, as one diff the owner approves:

- `.teamwright/progress.json` — only the keys needed: `areas`, `area_rules`, `milestone {name, stages}`, `sources`, `extra_command`. The format is in the docstring of `${CLAUDE_PLUGIN_ROOT}/scripts/tw-progress.py`.
- `sources` when the repository has Spec Kit lists (`specs/*/tasks.md`): `[{"kind": "spec-kit", "glob": "specs/*/tasks.md"}]`, never through `extra_command`. Compare the totals before and after, and propose `design_ref` with item ids, or `feature:`, for records that already cover items: without it the work is counted twice.
- `extra_command` only for work that lives outside task records and has no source kind — a project script (e.g. `scripts/progress-extra.py`, stdlib only, read-only, JSON on stdout) that ports what the existing command reads. It reports next to the records; it never changes their counts. Work that should be task records is a sprint task to convert it, not an extra source.
- `.teamwright/progress.md` — a few lines: what the existing command reported that this report must keep (sections, where owner actions are recorded, a gate shortcut), and which sources were left out and why.
- An existing progress command → keep, or replace with `/teamwright:progress` (owner decides; removal is `git rm` on "yes").

Run the script again and show the result before committing; commit on "yes" (`docs(progress): adapt the report to this repository`).

## 4. The page (`--html [FILE]`)

```bash
git fetch -q; python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-progress.py" --html
```

(add the file when the owner named one). The script counts and renders; do not edit the file, and do not write a page of your own instead. Answer with the path it printed and three lines from the page: the headline, the signals that are not green, and how many decisions wait.

- The nearest stage has no date, or the page says that the plan does not call a finished stage delivered → propose the edit of its Target date or Status in `docs/plan.md`; write it on "yes". `dashboard.target_date` in `.teamwright/progress.json` is for the whole backlog.
- "Not written: the file exists" → name another file; never delete the owner's.
- The page holds open questions and costs. Publish it (an artifact, a site, a message) only when the owner asks for that, exactly as the file is, and private where there is a choice.
