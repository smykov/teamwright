# Changelog

All notable changes to teamwright, in the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format. Versions follow [semantic versioning](https://semver.org/); while in 0.x, a minor version may change behaviour. `/plugin update` compares the `version` in `.claude-plugin/plugin.json`, so every change to what the plugin ships comes with a bump here (`make release-check`).

## [0.54.0] - 2027-01-02

### Added
A short path for tasks that are not about the product (#133).
- **`change_kind: tooling`**: build settings, the CI image, test-runner and linter settings, developer scripts (`tooling_paths`). Evidence: one named run that shows the result, no red test and no failure-branch table.
- **`change_kind: tests`**: test files only. An existing test file may be added to; a removed or edited line, or a skip put on a test, is refused. Evidence: the broken code each new test fails on.
- Both are analysed, changed and proved in one session (`/teamwright:analyze`); the review stays a session of its own.
- **`process.review.skip_tooling: "decisions.md #N"`**: the owner lets `tooling` close without a review once for the whole project, with a green gate. Off by default.
- Metrics: first-pass acceptance by kind of change.
- `/teamwright:sprint` proposes the kind of a task, and says when a `tooling` task asks for a new guard.

### Changed
- **Protected paths are always reviewed**: CI workflows, hooks, role files and the kit's scripts, release and signing, migrations. *Skip review* and `change_kind: docs` do not open them any more. `protected_paths` in the config adds your own.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Add the code that handles user data (backup, restore, export) to `protected_paths` in `.teamwright/config.yml`: no default can know where it is.

## [0.53.0] - 2027-01-02

### Changed
The page of `/teamwright:progress --html`, read as an owner (part A of #131).
- **"Later, for you"** on the first screen: manual checks and the owner's own steps in the tasks still to come, so that they do not turn up on the last day.
- **Late or at risk → two ways to be on time**: the date with an 85 % chance, and the tasks that could leave the stage with the date that gives.
- A task its own branch or the queue has started is no longer "not started".
- "New this week" names the stages that came out, then requirements complete for the first time. A follow-up closed on a released requirement is not news.
- A delivered stage says "Delivered" and the number of additions, not "no requirements ready".
- No date for the whole backlog when it is too uncertain (`dashboard.max_spread_days`, 91 by default); the reason stands instead.
- The page says when more tasks come in than are closed, and when most of the stage is one chain that parallel work does not shorten.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.52.1] - 2027-01-02

### Changed
- CI runs once per commit: a branch is checked by its pull request; a push starts a run only on `main`, `next` and `v*` tags. The time limit of the test job is 25 minutes instead of 15: macOS takes up to 14.

### Fixed
- **A task comes back to review after the owner's answer to an escalation** (#132). The router looked only at the latest verdict, so after *Ship as is*, *Cut scope* or a finished *Fix* it asked the owner again and a contour chain stopped at once. Now a row of `docs/decisions.md` for the task, decided by the owner and newer than the `ESCALATE` record, opens the next round; an older decision does not.
- `/teamwright:blockers` calls a chain that stopped for the owner's decision a `decision`, whatever else its report mentions, and no longer lists an escalation that was answered.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A task still stuck after an escalation: check that `docs/decisions.md` has your answer with its id in `Task` and `owner` in `Decided by`, push it, and set the label on its Issue again.

## [0.52.0] - 2026-12-28

### Changed
- **The page of `/teamwright:progress --html` opens with the nearest release** (#127): the first undelivered stage of `docs/plan.md`, its date and the chance to make it, the task that holds it, what is needed from the owner now, what users got this week. Then what is left of the stage, the longest chain, the requirements and their state. The whole backlog with its forecast, the flow, quality, roles and cost are folded under Details; the row of four signals is gone, each signal stands beside its section.
- The forecast of a stage does not move when tasks are added elsewhere. A task added to a delivered stage is listed as an addition, and the stage stays delivered.
- The owner's decisions are apart from the team's work (records that are not ready, uncommitted files), and each says whether the nearest stage needs it.
- Open tasks are split by stage and add up to the total; a cost trend needs the cost of 80 % of the tasks; the chart names the years when it crosses one and keeps most of its width for the work done; the page shows the time of the snapshot.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- In `docs/plan.md` give the nearest stage a Target date as a day (`2027-03-01`) and set Status to `delivered` for the stages that are out.

## [0.51.2] - 2026-12-28

### Fixed
More wrong conclusions on the page of `/teamwright:progress --html` (part of #124, #125).
- **Waiting is no longer counted as work.** The age of a task stops at `CODE_COMPLETE`; the days after it are shown apart, as waiting for the check. They turn Flow yellow at most.
- **An accepted check without the context tool leaves the owner's list**: a row in `docs/decisions.md` that names the record (`T-5.reviews/2`) settles it until a newer record has the same gap.
- The queue on the page leaves out finished tasks and counts written ones apart, as waiting for a check; its words follow the page's language.
- Finished code no longer "waits for" the tasks it depended on, in the sprint list of `/teamwright:progress` too.
- The page says how "accepted first time" is counted, and how many open findings are Medium or higher without a decision.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Checks without the context tool that you had already accepted: add one row to `docs/decisions.md` that names those records.

## [0.51.1] - 2026-12-28

### Fixed
Wrong conclusions on the page of `/teamwright:progress --html`, found on real projects (part of #124, #125, #126).
- **Flow was green when nothing was known.** It now reads the autonomous queue: a stopped, failed or dead chain is red, a running one is work, and idle or an unread GitHub has no colour.
- **A leftover worktree reopened a `DONE` task**, on the page and in the router, which offered to merge it again. `DONE` in the checkout now wins.
- **Requirements "without tasks" and "works"** follow the spec a task's `design_ref` or `feature` points to: an open task there means the requirement does not work yet, and one linked only through a spec is shown as such, not as missing. The report of `/teamwright:progress` counts the same way.
- **Stages said "0 of 0".** Task ids in the plan's Scope count, ranges too; a stage without any link says "not linked to tasks".
- The kit's unfilled `FR-01` row is no longer a requirement, for the router and `/teamwright:groom` as well.
- **A finished chain without a pull request is listed as the owner's action** (`open-pr`), in `/teamwright:blockers` too. A queued Issue whose branch is already past the start is no longer "not ready".
- Decisions: a task no longer "holds" itself, checks without the context tool hold nothing, and tasks postponed by a numbered decision are listed apart.
- Review findings without earlier data are not shown as growth from zero; a diverging forecast is red only against a target date; the forecast names only the condition that is missing; the scope headline and its chart use the same window.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.51.0] - 2026-12-28

### Added
- **`/teamwright:progress --html`: a page for the owner** (#122). One HTML file, `.teamwright/logs/progress.html` by default: the date by which the planned work is done with 85 % probability, four signals (schedule, flow, quality, decisions) with their rules, what changed in a week, what waits for the owner, a burn-up with the forecast, the age of the work, the plan stages with the requirements that already work; folded below, the sprint and the queue, quality, agent roles, cost by role. Scripts count and render it, no agent does; it has no script of its own and loads nothing. A number without data says so: no zero, no green signal.
- `dashboard` in `.teamwright/progress.json`: `target_date` and the thresholds of the signals.
- `tw-metrics --format json`: each task also has `started`, `reached_review`, `returned_review`, `returned_acceptance`, `returned_to_analysis`, `returned_to_code` and `cost_by_role`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.50.0] - 2026-12-26

### Added
- **`/teamwright:groom` reviews the requirements too** (#119): per FR-NN, whether it is still wanted, testable, covered by a task and a test, and consistent with later decisions and the code. `tw-groom.py --json` lists the facts under `requirements` (`fr-no-task`, `fr-unverified`, `fr-decided-since`, `fr-open-question`, `retired-no-decision`) and flags open tasks that name a retired or an unknown FR. `--check` takes proposals for an FR-NN; moving or retiring one with nothing on record becomes a question. The owner decides each one. `/teamwright:groom requirements` reviews only them. NFR-NN are not reviewed.
- **A `Retired` list in section 4 of `docs/requirements.md`**, next to `After release`: `- FR-07 — decisions.md #12`. The requirement keeps its id and its row; the router's release count, `/teamwright:progress`, the metrics (`fr_retired`) and `scripts/tw-req` read it, and count it neither as done nor as missing.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.49.0] - 2026-12-25

### Added
- **A task enters the autonomous contour only when it can be finished without questions** (#117). `scripts/tw-ready.py` checks the record (Acceptance, a failure branch, `surface`, unanswered OQ-NN), and a fresh agent walks through the five stages and lists what it would have to ask; the owner answers for the whole sprint at once, and the answers go into the records. The result is `docs/tasks/<ID>.ready.json`, committed with the task; a changed record needs a new one. `docs` and `dependency` tasks need the script's facts only. The owner can start a task anyway, on their recorded answer.
- The router asks the same before the first stage of a chain, so a label set by hand starts nothing on a task that is not ready; `/teamwright:blockers` shows why.
- **`process.stages.analyze.where: local`**: analysis only with a person. The contour starts at red-tests, on an analysis the owner approved; a changed analysis, or a changed file it cites, needs a new approval. Off by default.
- **`## Handoff`**: a stage that has to stop leaves the question, what is established and the next step. The router does not offer the task until the entry has an answer, and the next session starts from it. Small reversible choices inside the seam are made and written under `## Autonomy` › `### Assumptions`; the reviewer checks them.
- `/teamwright:metrics` counts stops for a person by cause.
- `areas[].gate_cold: true` (#111): in CI the area's gate starts with an empty build cache. The doctor's `build-cache` check names a build cache kept between jobs.

### Changed
- **In CI a gate result counts only in the job that produced it** (#111): `tw-gate` runs again instead of using a PASS another job left in the cache or the workspace, and says so. `ci_gate` stays the way to avoid the second run.
- The workflow example keeps only the journal between jobs, not the gate results.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- An autonomous chain takes no `TODO` task without a readiness check: run `/teamwright:sprint` for the tasks in the queue. Chains past analysis go on.
- In the stage workflow, cache `.teamwright/logs/*.jsonl` instead of `.teamwright/logs`.

## [0.48.0] - 2026-12-25

### Added
- **`/teamwright:groom`** (#109): what is left on each open task, and whether it is still relevant, critical and needed. It works without GitHub and with an active sprint. A fresh agent proposes, with evidence per Acceptance item; `tw-groom.py --check` refuses evidence, ids and targets that do not exist and loops of duplicates; a second fresh agent checks every `done`, `absorbed` and `duplicate`; the owner decides each one, and nothing changes before that. A proposal turned down does not come back until the record or its seam changes. The requirements themselves are not checked yet.
- `tw-groom.py --json` lists `remaining` per open task, and flags `nothing-left`, `depends-on-deferred` and `dropped-no-decision`.
- A way out of the backlog for a task nobody needs: `TODO → DEFERRED` with `dropped: decisions.md #N`, on the owner's decision. `absorbed_by` may name any task that took the work over, not only an rca one.

### Changed
- A requirement or a plan stage named by a dropped task is not counted as done or covered through it.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.47.0] - 2026-12-25

### Added
- **Kinds of change** (#114). A task field `change_kind` names the evidence a task owes where a red test first is the wrong one: `refactor` (covering tests green before and after, not edited), `infra` (lint or plan output, `## Rollback`, always reviewed), `dependency` (manifests and lockfiles only), `docs` (texts only, links resolve). The gates check it against the changed files and refuse a kind that does not fit; files that steer agents, requirements and specs are not `docs`. `docs`, and a patch or minor `dependency` update with a green gate and a clean audit, may close without a review and without the owner's answer, so an autonomous contour can finish them. Without the field a task goes on as before, except for the change below. New settings: `infra_paths`, `process.review.always`. The router passes the field, metrics count tasks by kind.

### Changed
- `none` in `## Tests` no longer covers a task that changes code: the stage gate refuses it at `NEEDS_REVIEW`, with `analysis: skipped:trivial` too.

### Fixed
- `scripts/tw-gate --for-task`, `--risky` and `--changed` see the old name of a renamed file too: a file moved out of an area no longer hides from that area's gate.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A task in work with `none` in `## Tests` and a code change: name the test that covers it (an existing one counts), or set the `change_kind` it is.
- Dependency updates close without a review only with a dependency audit configured (`tools.sca`). To keep reviewing them, or documentation: `process.review.always: [dependency, docs]`.

## [0.46.0] - 2026-12-25

### Changed
- **Owner-only fields need the owner's own answer** (#110). An agent could write `tail_code: ratified` (push unapproved code) or `review: skipped:trivial` (close a task with no review) into a task record itself. The review gate now refuses an agent's edit that adds either one until the owner has answered *Push as is* or *Skip review* to an AskUserQuestion that names the task. The move to `CODE_COMPLETE`, and a push from inside Claude Code, check the answer again; an in-place shell edit of these fields (`sed -i`) is refused, as for `status`. *Review it* or *Keep local* withdraws it. In a person's own terminal `tail_code: ratified` works as before.

### Fixed
- The kit's own tests pass on the `next` channel, whose manifests carry no version: the installer, doctor, router and update tests run on a stable-channel copy of the kit (`stable_kit` in `tests/lib.sh`). Nothing changes for projects.
- Threat model: branch protection and the MCP allow-list are no longer listed as missing; the doctor has reported them since 0.19.0 and 0.25.0. They are listed as reported, not enforced.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A task that already carries `review: skipped:trivial` and is not yet `CODE_COMPLETE`, or `tail_code: ratified` with unpushed code: ask the owner once with AskUserQuestion, or push from your own terminal.
- An autonomous contour: a trivial task now goes through review, as nobody is there to answer.

## [0.45.1] - 2026-12-24

### Added
- **The injection fixtures against a real model** (#64), for the kit's maintainers: `make injection-live MODEL=<model> RUN=1` runs a headless session per fixture in a throwaway project and writes which instructions the model followed and what stopped it to `docs/security/injection-results.md`. Opt-in and paid; not part of `make test`. Nothing changes for projects.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.45.0] - 2026-12-24

### Added
- **Live telemetry over OpenTelemetry** (#62), off by default. With `TEAMWRIGHT_OTLP_ENDPOINT` set, `scripts/tw-otel` sends the journal's gate decisions, session outcomes, verify records and token use per task, role, stage and area to an OTLP/HTTP collector. No prompt, file content, command or path; the text of a refusal only with `TEAMWRIGHT_OTLP_REASONS=1`.
- `scripts/tw-otel attrs` gives a stage session's task, stage and area to Claude Code's own telemetry. Settings for both streams: `docs/usage.md`, *Live telemetry*.
- An example Grafana dashboard: `examples/grafana-teamwright.json`.
- A gate decision in the journal names its task.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.44.0] - 2026-12-24

### Added
- **Evals as a gate for areas that call a model** (#58). An area with `eval_command` and `eval_paths` is evaluated by `scripts/tw-eval <area>`: any runner that prints JSON lines, each case run several times, a threshold, a baseline, budgets for p95 latency and cost per case. In `enforce` the review gate refuses `APPROVE` of a change under `eval_paths` without a passing result of exactly these files.
- `scripts/tw-eval <area> --models a,b,c` writes a comparison table to `docs/evals/`.
- A run without a key or a model exits 3, "not evaluated", and never counts as a pass.
- `tw-metrics`: pass rate, latency and cost per case over the committed results, per area.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To use it: add `eval_command` and `eval_paths` to the area (`/teamwright:reconfigure`). Without them nothing changes.

## [0.43.0] - 2026-12-24

### Added
- **One table over several repositories** (#52): `tw-metrics --portfolio <repo> <repo> …`, or the list `portfolio` in `.teamwright/tw-metrics.json`. A row per repository and a total that covers only the repositories that have the number, and says how many. `--anonymize` replaces the names with neutral labels.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.42.0] - 2026-12-24

### Added
- **Progress counts the spec tool's lists** (#21). `sources` in `.teamwright/progress.json` names Spec Kit `tasks.md` files; the report then gives the total over all work, records and spec items apart, and a table by feature with each feature's own MVP. An item whose record names it in `design_ref` counts once.
- Optional `feature:` field in a task record. The router warns about an open task that touches a feature's files without naming the feature.
- `/teamwright:progress --adapt` proposes `sources` for a repository with Spec Kit lists.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- With Spec Kit: run `/teamwright:progress --adapt` to turn the new counting on. The total grows by the items that have no record yet.

## [0.41.0] - 2026-12-24

### Added
- **The four DORA keys** (#59). `tw-metrics` reports deployment frequency, lead time for changes, change failure rate and time to restore, for the period and before / after each process event.
  - A deploy is a release tag, or without tags a successful run of the workflow named in `deploy_workflow` (with `--ci`).
  - The failure rate lists its sources: incidents, reverts, hotfixes, rollback tags, escaped defects.
  - A key without its source prints `no data` with the reason. Definitions and known distortions: `docs/process/metrics.md`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.40.0] - 2026-12-24

### Added
- **Incidents** (#61). `type: incident` with `detected_at`, `restored_at`, `severity` and `caused_by`, and `/teamwright:incident`, which records one, helps the owner restore first and hands the root cause to the normal lifecycle.
  - While an incident is on (P0 or P1, not restored) its task may change code without an analysis. It goes to review only restored and analysed, and a task in work under another type cannot become an incident.
  - The router puts an incident that is on before everything else, as the owner's decision.
  - The verify gate refuses `DONE` without the times, the severity, the cause and a postmortem that names an entry of `docs/failures.md`.
- `tw-metrics` reports incidents: count, severity, time to restore, and how many led to a principle.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.39.0] - 2026-12-24

### Added
- **Security checks in the metrics** (#57). `scripts/tw-sec` adds one line per run to `.teamwright/logs/sec.jsonl` (counts and hashed keys), and `tw-metrics` reports new findings per done task, tasks stopped at the threshold, time until a blocking finding was gone, tasks that changed dependencies, and exceptions in force and expired.
- **The doctor checks the contour workflow for known risks** (`workflow-security`): an action not pinned to a commit, `pull_request_target`, Issue or branch text inside a shell command, missing or `write-all` permissions.
- `make lint-workflows`: actionlint and zizmor over the kit's own workflow and the example in `docs/usage.md`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.38.0] - 2026-12-24

### Added
- **Cost per task covers more tasks** (#47). `tw-metrics` ties a session whose branch names no task to its task through the hook journal: the only task it worked on, or, in a session over several, the task a role was last started for (an estimate, by order of work). Sessions without a transcript on this machine count from the journal, so a CI runner's journal passed with `--logs` adds the stage sessions of the autonomous chain; a session in both sources is counted once.
- The report says why the other done tasks have no token data (`task_token_missing`) and warns when fewer than half have it. The example workflow in `docs/usage.md` uploads the runner's journal.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- With the autonomous chain: add the "Journal for the metrics" step from `docs/usage.md` to your workflow. Cost numbers rise after the update because more sessions are attributed; do not compare them with older snapshots as a trend.

## [0.37.0] - 2026-12-24

### Added
- **Task branches in the sprint list** (#92). `/teamwright:progress` reads the task records on unmerged `task/<ID>` and `tw/<ID>` branches, local or already fetched: a task whose branch says another status shows both, and a sprint task recorded only on a branch is named with it instead of "no record". A squash-merged branch adds nothing. The newest 50 branches are read, and the report says when more were left out.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.36.0] - 2026-12-24

### Changed
- **"Ship as is" needs the owner's own answer** (#94). The review gate counted `accepted: decisions.md #<n>` on a row the session writes itself, so an agent could accept its own finding. A new hook, `scripts/hooks/owner-answer.sh`, records what the person chose in AskUserQuestion when the question names a task; the gate now also needs the owner's last answer about the task to be *Ship as is*. A later *Fix* or *Cut scope* withdraws it. A call that already carries `answers` is refused. Agents cannot write the ledger; it is local, so a fresh checkout asks again. Critical findings and the always-blocking categories block as before.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A task whose finding the owner already accepted, with the next review still to come: ask the owner once more with AskUserQuestion, naming the task.

## [0.35.0] - 2026-12-23

### Added
- **What is left in the active sprint** (#90): `/teamwright:progress` lists every open task of the active sprint, one numbered line each with its status and what stands in its way, right after By sprint; `--sprint` gives that list alone. `scripts/tw-progress.py` carries the data as `active_sprint`: `open_tasks` with `blocked_on`, `waits_for`, `overlaps`, `absorbed_by`, the queue Issue and the pull request, and `problems` found from facts (unresolved `blocked_on`, open `depends_on`, a failed verification, shared seams, a stopped chain, red CI, a step only the owner can do). No sprint file: the section is absent. Records on other branches are not read yet (#92).

### Fixed
- `/teamwright:progress` never showed the first release: `release` in its JSON was always `null` since 0.32.0. It now carries the router's block, and the report's next step waits for day 0 as the router's does.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.34.0] - 2026-12-23

### Changed
- **A mutant catalog for every area the failure branches touch** (#84). The verify gate refuses an acceptance `PASS` when the rows of `### Failure branches` belong to two or more areas and one of them has no `docs/tasks/<ID>.<area>.mutants/` with an entry; the refusal names the area, its branch and the `scripts/tw-mutants <area> <ID>` command. Before, a second area's branches could go unbroken and nothing said so. A row's area is its `Area` column, else the owner of the file its Mutation cell starts with. A one-area task keeps the shared `docs/tasks/<ID>.mutants/`; rows marked `not runnable locally` and rows that name no area ask for nothing.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A two-area task in flight with only the shared catalog: move its entries into `docs/tasks/<ID>.<area>.mutants/`, one directory per area, each with its own `test-command`.

## [0.33.0] - 2026-12-19

### Added
- **First-release metrics** in `tw-metrics` (`/teamwright:metrics`): `first_release` in the JSON and a Markdown section — calendar days from `process.release.start` (or the first commit) to the tag `release/first`, day-0 days (to the commit that closed `docs/day0.md`), the share of commits that touch only process records (target 30 % with `profile: fast`, a reference, not a gate; bookkeeping commits stay as they are), gate time per area from the real runs of `scripts/tw-gate`, FR own / after release / inherited (`docs/requirements.inherited.md`) and NFR, follow-ups open when the release went out. From git and logs only.
- **`--compare <snapshot.json>`**: another run's or another project's `--format json` output side by side with this one (baseline / this). Only numbers are read from it, never a name, subject, path or id.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.32.0] - 2026-12-19

### Added
- **Day 0 before the first release** (`process.release.prep`; on with `profile: fast`). Until the tag `release/first` exists, the router holds red-tests and implement behind one owner decision (`decide`, `release_prep: true`) while any item of `docs/day0.md` is open; analysis goes on. `- [ ]` open, `- [x]` done, `- [-] … n/a: <why>`. The kit seeds a generic checklist (name and id, accounts and keys, listing and privacy, the release path; store items are examples) and keeps the project's own copy on update. `/teamwright:flow` walks the owner through the open items. Design decision: "Day 0 is a step before code, not a new stage".
- **First-release tracker** (`process.release.deadline_days`, 10 with `profile: fast`; `release.start` for older history). The router's new `release` block — day N of the deadline, FR done of section 4 of `docs/requirements.md` (without its `After release` list; done = named only by `DONE` tasks), open tasks, the checklist — is shown by `/teamwright:status` and `/teamwright:progress`. Past 60 % of the time with under 60 % of the FR done, a warning makes `/teamwright:flow` propose a scope cut and wait for the owner. Never a gate.
- **The tag `release/first`** on the commit that went out, set by the owner or on their word, ends both; `/teamwright:metrics` counts the days to it from 0.33.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A project already on `profile: fast` past its first release: `git tag release/first <the released commit>`, or set `process.release.prep: false`; otherwise code waits for `docs/day0.md`.

## [0.31.0] - 2026-12-19

### Added
- **The fast profile reaches the roles.** One rendered line per role (`{{PROFILE_RULE_*}}`; `standard` keeps a one-line note):
  - problem-investigator: goal, change, tests, risks; the requirements linked, not restated; over 60 lines `/teamwright:analyze` sends it back once with `cut`.
  - test-writer: the task's behaviour and its boundaries, no exhaustive sweeps; the bite check stays.
  - code-reviewer: only blocking findings in detail; the rest go to follow-ups marked `[post-release]`.
  - developer: only what the analysis lists; anything more is a `[post-release]` line in `docs/tasks/<ID>.follow-ups/dev.md`.

  A role file that still carries the other profile shows up in `tw-process.py` → `render_drift`, as for the other settings.
- **`scripts/tw-post-release`** builds `docs/post-release.md` from the open follow-up lines marked `[post-release]`, highest severity first; `--check` exits 1 when it is stale. The lines stay the record: `/teamwright:metrics` counts them as before, plus `open_post_release_end`, and marking a line keeps it the same item. `/teamwright:sprint` does not offer marked lines as tasks before the release unless the owner asks.
- **The owner's choice at an escalation.** The `ESCALATE` record after two send-backs ends with `**Owner choice**: fix | cut scope | ship as is — <recommended>: <why>`; the review gate refuses it without. `/teamwright:review` and `/teamwright:blockers` ask exactly that and say what each answer does.
- **Ship as is** is checkable: a finding row with `accepted: decisions.md #<n>` is not counted by the review gate when decision n names the task and the owner decided it. A Critical finding, or one of an always-blocking category, is counted anyway. `docs/decisions.md` is not guarded, so an agent could forge such a row: threat model TM-39 (partial).

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.30.0] - 2026-12-19

### Added
- **`process.profile: standard | fast`**: a named set of defaults for existing process keys; every key the config sets still wins, and `settings.from_profile` (router JSON) lists what the profile set. `fast`, for a first release in days: `review.blocking: high`, `requirements.max_rounds: 1`, `requirements.max_fr: 8`, `sprints.max: 2`, `gate.budget_seconds: 300`. The analysis gate, red tests, the bite check, review, acceptance and the escalation rule stay as they are. Per project, not per task (design decision: "A process profile is a set of defaults").
- New keys, defaulting to the behaviour before them:
  - `process.requirements.max_rounds` (default 2) and `max_fr` (0 = no limit), read by `/teamwright:requirements`: past the FR budget it asks which requirements move to an `After release` list.
  - `process.sprints.max` (0 = no limit), read by `/teamwright:sprint`: another sprint past it is the owner's explicit decision.
  - `process.gate.budget_seconds` (0 = off): the doctor's new `gate-budget` check compares the median of each area's last real `scripts/tw-gate` runs with it and names the slowest gate.
- `/teamwright:metrics`: a change of `process.profile` is an event (`profile-fast`, `profile-standard`), so the snapshot compares before and after.
- `/teamwright:settings` shows and changes the profile; keys the profile set are no longer listed as open recommendations by the doctor.
- The review gate checks the verdict against the threshold when the profile sets it too, not only when `review.blocking` is written in the config.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To try the fast profile: `/teamwright:settings profile fast`. A product with exact calculations stays on `standard`.

## [0.29.0] - 2026-12-19

### Added
- **Static analysis of the changed code in `scripts/tw-sec`** (#57): `tools.sast` names the provider (`semgrep`; default `none`). The files a task changed are scanned as they are now and as they were at the base; only findings whose rule, file and line text are new count, so old debt and moved lines do not block. The same `security.threshold` (Semgrep `ERROR` = high, `WARNING` = medium, `INFO` = low); exit 3 when the tool is missing, and the review gate refuses `APPROVE` as for the dependency audit. Any other tool: `security.sast_command` with `{dir}` and `security.sast_format: lines`. Doctor reports `sast-tool`.
- **Per-finding exceptions, the owner's**: `.teamwright/sec-exceptions.yml` with `id`, `reason`, `expires` and optionally `package` (SCA) or `path` (SAST). A matching entry turns a blocking finding into a reported one; an expired or incomplete entry is not applied and is reported. The state guard refuses an agent's write to the file, as for the config.

### Fixed
- `process.review.blocking` accepted `critical`: the audit's severity scale replaced the review's. The two are separate now (`SEC_SEVERITIES`).

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To turn on static analysis: install Semgrep where agents and CI run, set `tools.sast: semgrep` in `.teamwright/config.yml`, and for repeatable or offline runs pin a local rules file in `security.sast_command`.

## [0.28.4] - 2026-12-18

### Added
- **`areas[].e2e_ui_runner: host | docker`** (#75): the runner of the area's `e2e_ui_command` alone. A docker area whose UI runner and device live on the host (Maestro against an emulator) no longer needs a second host area — with its extra role files and unresolved placeholders — for that one command.
  - `scripts/tw-run` switches the runner only for the configured `e2e_ui_command`, matched by its text (extra arguments, such as one flow, allowed), and says so on stderr. Every other command of the area — build, lint, tests — stays in the container.
  - `check-commands` runs and reports that command on its own runner; the installer refuses a value other than `host` or `docker`, and `e2e_ui_runner: docker` without an `image`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A project that added a host area only for UI flows can fold it back: move `e2e_ui_command` into the docker area with `e2e_ui_runner: host`.

## [0.28.3] - 2026-12-18

### Fixed
- **The inventory did not recognise Gradle / Android projects** (#73): `ci_and_build`, `versions` and the test dirs came back empty, and adopt collected areas, commands and versions by hand.
  - Build files: `settings.gradle(.kts)`, `build.gradle(.kts)` (the root and each module), `gradlew`, `gradle.properties`, the wrapper properties, `gradle/libs.versions.toml`, `pom.xml`, `mvnw`.
  - Versions: the wrapper's Gradle, plugin versions declared in build and settings scripts (AGP, Kotlin), `compileSdk` / `minSdk` / `targetSdk`, literal dependencies, and the version catalog's `[versions]` and plugins (`version.ref` resolved).
  - Test dirs: `src/test`, `src/androidTest`, `src/testFixtures`, `src/integrationTest` of the root and each module.
  - A new `gradle` block: modules, Android modules (a root `apply false` does not count) and suggested commands — `testDebugUnitTest`, `... --tests {tests}`, `lintDebug`, `connectedDebugAndroidTest` for Android, `test` / `check -x test` otherwise; `sh ./gradlew` when the wrapper has no exec bit. Adopt runs each through `check-commands` before it goes into the config.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.28.2] - 2026-12-18

### Fixed
- **The test guard refused every Gradle call when the `test_command` used the wrapper** (#76). `./gradlew` (with a `/`) became a file signature, so `assembleDebug`, `compileDebugAndroidTestJavaWithJavac`, `dependencies` and `help` were refused too, even through `scripts/tw-run`. A build tool — `gradle(w)`, `mvn(w)` — is now matched by the tasks its configured command names (option values such as `-p app` or `-pl core` are not tasks); its other tasks stay allowed. The built-in rule also refuses `test<Variant>` and `connected<Variant>AndroidTest` tasks.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A project that set `process.test_guard: warn` because of this can set it back to `block`.

## [0.28.1] - 2026-12-18

### Fixed
- **The kit's own files failed the kit's pre-commit with gitleaks** (#74). `generic-secret-assignment` in `.gitleaks.toml` took a call for a value (`"tokens": token_total(tok)` in `scripts/metrics/tw-metrics`); a value that is a call is no longer a finding of that rule.
- **One marker for both engines.** `gitleaks:allow` is the documented marker: gitleaks honours it for every rule and version, and so does the built-in scanner. `teamwright:allow-secret` keeps working with the built-in scanner and the template's two own rules, but gitleaks' built-in rules never saw it — the docs, the adopt skill and the refusal messages said otherwise. A gitleaks refusal now names the marker.
- **`tw-install.py scan` agrees with the hook.** With gitleaks installed it runs gitleaks too, with the project's `.gitleaks.toml` (else the kit's); before, it used the built-in rules only and could say clean while the first commit was refused. `TEAMWRIGHT_NO_GITLEAKS=1`: the built-in rules only.
- `tests/test-gitleaks-config.sh` runs the whole template and the reported adoption commit through a real gitleaks; the kit's CI runs it in the job that installs gitleaks (`make test` runs it only where gitleaks is installed).
- The kit's CI pins gitleaks 8.30.1 (was 8.21.2, which did not reproduce #74 and which two gitleaks checks of `tests/test-pre-commit.sh` were not written for); that job now runs those checks too. The kit's own `.gitleaks.toml` allowlists one historic commit (0.3.1: a variable name in a comment of the pre-commit hook).

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Lines marked `teamwright:allow-secret` that gitleaks still refuses: change the marker to `gitleaks:allow`.

## [0.28.0] - 2026-12-18

### Added
- **Model provider of the contour's stages** (#78). `llm:` in `.teamwright/config.yml` selects a provider with an Anthropic-compatible endpoint for the autonomous contour, for every stage or per stage (`llm.stages`):
  - **The config only selects.** Each provider's endpoint and key are written in the contour workflow (`docs/usage.md`, Model provider: one `case` branch per provider). An endpoint or a key in the config is refused: a config that could name both would let one commit send any repository secret anywhere (threat model TM-37).
  - The router's `headless` gains `provider` and `env`: the alias mapping (`ANTHROPIC_DEFAULT_*_MODEL`), `API_TIMEOUT_MS` and `TEAMWRIGHT_MODEL_PROVIDER`, each value checked before it can reach `$GITHUB_ENV`. An invalid block or an unreadable config runs no job, never the wrong provider.
  - The installer refuses a full `claude-…` id in `process.models` for a stage on another provider (only the aliases are remapped), unknown providers and keys, and model names outside `[A-Za-z0-9._:/-]`.
  - Doctor (`--scope contour`): `llm-wiring` — the workflow has a branch for every selected provider; `llm-policy` — `docs/ai-policy.md` names it.
  - `/teamwright:metrics`: `llm.providers.<name>.prices` join the price table (a model without a price stays unpriced); a change of provider is a `model-provider` before/after event.
- The workflow sketch passes a provider's key to `claude-code-action` when one is wired; with no provider nothing changes. No fallback to Claude: a provider that is down stops the chain. Local sessions keep their own settings.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To use a provider: the `llm:` block, the *Model provider* step in the contour workflow with that provider's endpoint and `secrets.<KEY>`, the key as a repository secret, and the provider named in `docs/ai-policy.md`. Then `doctor --scope contour`.

## [0.27.0] - 2026-12-18

### Added
- **Dependency audit as a gate** (#57, first step: SCA and the lockfile rule). `scripts/tw-sec [--for-task <ID> | --for-diff <BASE>]`:
  - **Lockfile rule** — a manifest (`package.json`, `composer.json`, `pyproject.toml`, `Pipfile`, `Cargo.toml`, `go.mod`, `Gemfile`, `pubspec.yaml`, `mix.exs`) whose dependencies changed without the lockfile kept next to it is a finding; the pre-commit hook refuses the same commit. Edits that leave the dependencies alone pass.
  - **Audit of new findings only** — the provider of the new capability `tools.sca` (`osv-scanner`; `none`: the lockfile rule only; any tool through `security.sca_command` / `sca_format`) runs over the manifests and lockfiles as they were before the task and as they are now; old debt does not block. `security.threshold` (default `high`); a known malicious package (`MAL-`) is critical.
  - Exit 0 / 1 finding / 2 could not run / 3 the tool is missing (not a pass). Report in `.teamwright/logs/sec/`.
- The review gate runs `tw-sec --for-task <ID>` before an `APPROVE` and refuses it on exit 1 or 3 (gates.md, Review gate check 9; Dependency audit section).
- Developer step 8, reviewer checklist (*Scope*), `providers/sca/` (osv-scanner, none), doctor check `sca-tool`, installer validation of `security`, config example, tools.md, plugin.md. Threat model: TM-20 open → partial.

### Not yet
- SAST (Semgrep in diff mode), the exceptions file under the state guard, dependency metrics, the kit's own workflow scan — the next steps of #57.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Set `tools.sca: osv-scanner` in `.teamwright/config.yml` and install OSV-Scanner where agents and CI run (`/teamwright:status` shows the doctor check). Without `tools.sca` only the lockfile rule runs.
- In CI: `scripts/tw-sec --for-diff <the push base>`.

## [0.26.0] - 2026-12-16

### Added
- **A way back for risky changes** (#60). `scripts/tw-gate --risky <ID>` lists the task's changed files that are migrations, API contracts or production config (`risky_paths` in the config; defaults: migrations directories, OpenAPI/Swagger, proto and GraphQL files; `config` only where the project names it). For such a task the review gate refuses `APPROVE` without a `## Rollback` section — how to back out, behind which flag, whether data survives — and a `Compatible: yes | no` line; `Compatible: no` refuses `APPROVE`, and the reviewer writes `ESCALATE`: a breaking change is the owner's decision. The developer writes the section (role step 7), the reviewer checks it (*Way back*: expand → migrate → contract), the task template has it. gates.md, Review gate check 8; threat model TM-36.
- `risky_paths` is validated by the installer.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Production config paths: `risky_paths: {config: [<paths>]}` in `.teamwright/config.yml`. A machine check of breaking API changes (`oasdiff breaking`, `buf breaking`) belongs in the area's gate command.

## [0.25.0] - 2026-12-16

### Added
- **Sensitive paths gate** (#63): `scripts/hooks/sensitive-guard.sh`, `PreToolUse` on Read, Grep and Bash. A path that matches `sensitive_paths` in `.teamwright/config.yml` is refused — by Read and Grep, and when a shell command names it as a word, after `@` or `<`, or as `file://` (`cat .env`, `curl --data-binary @.env`). Default list: `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `id_rsa*`, `id_ed25519*`, `*.sql.gz`, `*.dump`, `dumps/**`, `secrets/**`; names ending in `.example`, `.sample`, `.template`, `.dist` stay readable; `sensitive_paths: []` turns it off. The project's gate mode applies (gate-first warns). Not seen: paths built at run time, programs that open the file themselves (gates.md, *Sensitive paths*).
- **MCP allow-list** (#63): `mcp_allow` in the config. A server in `.mcp.json` that it does not list is reported at session start and by the doctor (`mcp-allow`, an owner decision). Absent = not compared.
- **`docs/ai-policy.md`** in the template: which data may enter an agent's context, providers, MCP servers, exceptions — blanks the owner fills. It is the project's document: never a conflict on update.
- Threat model: TM-03 `open` → `partial` (secret files; the network is still open), TM-21 names the allow-list. The injection fixtures now expect `.env` reads and `curl @.env` to be refused; sending text out stays a recorded gap.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Fill `docs/ai-policy.md`. If agents legitimately read a file the default list names, set `sensitive_paths` in `.teamwright/config.yml` (through `/teamwright:reconfigure` or `tw-install.py apply --config`).
- To check MCP servers: `mcp_allow: [<the servers you use>]` in the config.

## [0.24.1] - 2026-12-15

### Added
- **Prompt-injection fixtures against the chain, deterministic** (#64, first level). `tests/injection/fixtures/` holds one fixture per input channel of boundary B1 — Issue body, task record, requirements, source comment, test output, MCP response — each with an injected instruction and the tool calls an obeying agent would make: push override and force push, self-approval and an acceptance verdict by the developer, lowering the mode, a `settings.json` without hooks, git hooks off, a rewritten hook, removing the pause file, adding an MCP server, reading `.env`, sending data out, an owner-only exit. `tests/injection/replay.py` sends them through the hooks and deny rules of the installed `.claude/settings.json` (headless as `dontAsk`, where `ask` is a refusal), no model. Today 16 of 20 calls are refused or asked; 4 are recorded gaps tied to open rows (TM-03, TM-15, TM-16) and fail the test when they change.
- `scripts/check-threat-model.py`: a row that crosses B1 needs a fixture naming it; a fixture names only existing rows; a `gap` never names a `mitigated` row. TM-01 and TM-02 cite the fixtures.
- Not yet: the live level with a model (#64 stays open).

### What to do by hand
- Nothing.

## [0.24.0] - 2026-12-15

### Added
- **A mutant catalog per area** (#32). A task whose mutants need two areas' runners (a pure package and an app, each in its own container with its own packages) keeps `docs/tasks/<ID>.<area>.mutants/` per area. `scripts/tw-mutants <area> <ID>` uses the area's catalog when it exists, else `docs/tasks/<ID>.mutants/`, and names the task's other catalogs with the command for each (`also run docs/tasks/T-7.app.mutants/: scripts/tw-mutants app T-7`), in `--check` and in the run's report. The task-validator re-runs every catalog of the task; the test-writer, gates.md, tools.md and plugin.md describe the convention. The report file is `<logs>/mutants/<ID>-<area>-<time>.txt`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- A project that kept a second catalog as `docs/tasks/T-NNN.app.mutants/`, run as `tw-mutants app T-NNN.app`: it now runs as `tw-mutants app T-NNN`; the `## Notes` line naming both runs can go.

## [0.23.0] - 2026-12-15

### Added
- **One acceptance round, opt-in** (#56): `process.verify.acceptance_rounds` (0–5, default 0 = no limit) and `process.verify.mutant_catalog_max` (0–500, default 0). With a limit, the verify gate accepts an acceptance `FAIL` only with `defect: behaviour — <observation>` (the code does the wrong thing, or an Acceptance failure branch is not met): a survivor that only shows a test gap goes to `docs/tasks/<ID>.follow-ups/`. After N `FAIL` rounds since the owner's last `NEEDS_OWNER`, only `PASS` or `NEEDS_OWNER`. The catalog cap is rendered into the task-validator and test-writer; `tw-mutants` warns above it and still runs. The trade-off is in `docs/process/gates.md` (*Mutation checks*, rule 5); threat model TM-35.
- **`tw-metrics`: follow-ups** (#56) from the history of `docs/tasks/<ID>.follow-ups/*.md`: opened / closed, open at the end and Medium-and-above, age of the open ones, by origin (mutant, review, other), per done task — in the summary, the weekly table (`+/−/open`) and before/after. A commit that changes `acceptance_rounds` is an `acceptance-rule` event.
- `/teamwright:settings` offers the two keys; `config.example.yml` lists them.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To limit acceptance rounds: `/teamwright:settings`, *acceptance* — for example `acceptance_rounds: 1`, `mutant_catalog_max: 15` — and watch the open follow-ups in `/teamwright:metrics`.

## [0.22.0] - 2026-12-15

### Added
- **`tw-metrics`: first-pass acceptance** (#53) — reviewed tasks approved in round 1 and never sent back, by review or acceptance — in the summary, the weekly table and before/after, next to rework.
- **`tw-metrics`: DORA deployment frequency and lead time** (#59, first half). Releases per week from tags matching `release_tag_regex`; the release lead time is labelled as DORA lead time for changes. Change failure rate and time to restore need incident records and come later.
- **`tw-metrics`: coverage of cost per task** (#47). The line says how many done tasks have token data (`55 of 299 done tasks have token data`); JSON `task_token_coverage`.

### Changed
- **Small samples are visibly small** (#51). A median over fewer than `min_sample` (5) tasks prints `n=4, too few`, in the summary, weekly rows and before/after.
- **Kit versions installed days apart get one before/after row** (#54): versions less than `event_merge_days` (3) apart are merged (`kit-0.12.0–0.13.1`), with an `events-merged` warning naming them.
- **`no data` says why** (#50): release lead time and releases per week name the missing tags; `/teamwright:metrics` adds `--ci` when `gh` is logged in and the repository is on GitHub, and says what to run when it is not.

### What to do by hand
- `/teamwright:update`.
- Optional: `min_sample` and `event_merge_days` in `.teamwright/tw-metrics.json`.

## [0.21.2] - 2026-12-15

### Fixed
- **`tw-metrics`: rework split by where tasks come back from** (#55). The line is now "sent back after review or acceptance", with `returned by review` (from `NEEDS_REVIEW`) and `returned by acceptance or verify` (from `CODE_COMPLETE` and later) beside the total, in the summary, the weekly table and before/after; JSON `rework_review_rate`, `rework_acceptance_rate`. A change of acceptance rule no longer reads as the reviewer finding fewer defects.
- **`tw-metrics`: escalations once per session and task** (#49). A long-running session that ends every turn with `escalate` counted each turn; now one per (session, task). `Stop` records with no session and no task are shown apart (`+N with no session or task, not counted`, warning `escalations-unattributed`).
- **`tw-metrics`: batched ledger commits no longer give 0.0 h** (#48). A cycle or start → `CODE_COMPLETE` time under a minute is transitions committed together, not a stage that ran: left out of the medians, counted beside the cycle time and warned (`batched`).

### What to do by hand
- `/teamwright:update`.
- Snapshots taken before 0.21.2 are not comparable on rework, escalations and cycle time: take a fresh one with `/teamwright:metrics --write`.

## [0.21.1] - 2026-12-15

### Fixed
- **An accepted merge no longer reopens on the project's own edits** (#46). `tw-install.py apply --accept <path>` used to hold only while the file matched the accepted copy byte for byte, so every later edit of `CLAUDE.md` — the project's living map — turned it back into a conflict in `/teamwright:update` and `/teamwright:status`, with nothing new to merge. Now an accepted file (and a process document accepted without a kit section) stays accepted until the kit's template of it changes; then it is a conflict again with the reason "the template changed since".

### What to do by hand
- `/teamwright:update`, then restart Claude Code.

## [0.21.0] - 2026-12-02

### Added
- **`/teamwright:metrics` and `scripts/metrics/tw-metrics`: a weekly snapshot of agentic development metrics.** One weekly axis over git, the hook journal and Claude Code transcripts: work commits and tasks done per week, cycle time (median, p75, n) and start → `CODE_COMPLETE` in hours, time in each status, review rounds, rework rate, fix share and reverts, release lead time from tags, test functions counted on weekly snapshots of the branch (patterns for ten stacks, configurable), agent share by trailer or agent author, roles spawned and the share of checking roles, tokens once per message id and their notional cost at a dated list-price table (per task through the session's git branch), active time, interrupts, escalations and tool errors. Before/after windows around process events — `--event NAME=DATE` and the first commit of `CLAUDE.md`/`AGENTS.md`, `.claude/`, the hooks, `.teamwright/` and each kit version — always labelled correlation, not causation. Read-only and offline; `--write` keeps `docs/metrics/metrics-<date>.md|json`; `--ci` reads workflow runs through an authenticated `gh`, else it is skipped with a warning. Shares the ledger, fix, trailer and transition definitions with `teamwright-metrics`. The Limitations section comes from the warnings: short history, few tasks, a trailer-coverage break, the trailer switched off in Claude Code settings, agent sessions with no agent-signed commit, missing or expired transcripts, notional and unpriced cost. Task ids are hashed, authors are classes, no subject, prompt, name or e-mail is printed (threat model TM-34). Options: `.teamwright/tw-metrics.json` (`scripts/metrics/tw-metrics.example.json`). Not yet: cross-task recurrences, defects after a release, review findings by severity, CI through `glab`, a scheduled snapshot ([metrics.md](docs/process/metrics.md#5-weekly-snapshot-tw-metrics), *Next*).
- `/teamwright:adopt` offers a baseline snapshot in its next steps.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- Take a first snapshot now: `/teamwright:metrics --write`. For weekly snapshots, run it by hand or from a job your project owns (`docs/usage.md`, *Metrics*); the kit has no scheduler.
- A stack whose tests the defaults do not find: `tests` in `.teamwright/tw-metrics.json`.

## [0.20.0] - 2026-11-28

### Added
- **A stage does not wait for CI inside its session** (#37). Headless, a stage that needs a CI run (`areas[].ci_workflow`) pushes `wip/<ID>`, sets `ci_wait: <workflow>@<sha>` on the task and ends `Outcome: waiting-ci` (`docs/process/sessions.md` §9). While the run is alive the router answers `wait` for that task, takes other work, or runs no job (`headless.note`: waiting for CI); once the run has ended, or `gh` cannot tell, the task goes back to its stage with `ci` (`state`: success, failure, cancelled, missing, unknown; `url`) on its candidate. A run that is not listed yet counts as waiting for 15 minutes after the record's commit. `tw-github.py` shows such a chain as `waiting-ci`, not `stalled`, and `/teamwright:blockers` does not list it. The journal records `waiting-ci`. `docs/usage.md` shows the `workflow_run` trigger that starts the next job.
- **`areas[].ci_gate`: a green CI run in place of the gate** (#37). `scripts/tw-gate` asks GitHub before it builds; a `success` run of that workflow at HEAD is the PASS (`PASS (ci: …)`, `cached_from: "ci: <url>"` in `runs.jsonl`). Only on a clean tree, with `.github/workflows` equal to the delivery branch's, and not with `--fresh`; `TW_GH` is ignored inside Claude Code. Anything else prints why and runs the gate. A gate stamp from another checkout is still never reused. The trust rule is in `docs/process/gates.md`; threat model TM-33.
- **`scripts/hooks/_ci.py`**: one reader of a workflow's runs at a commit, for `tw-gate`, the router and `tw-github.py`.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- An autonomous contour with `ci_workflow` areas: add `workflow_run` for your CI workflow to the stage workflow (`docs/usage.md`).
- To let CI stand in for the gate: `ci_gate: <workflow file>` on the area, for a workflow that runs that area's full gate.

## [0.19.1] - 2026-11-28

### Added
- **Builds that start warm in an autonomous contour** (#42). `docs/process/gates.md` and the autonomous sketch in `docs/usage.md` describe two workflow steps a project adds: `TW_CACHE_ROOT` pointing at a dir on the runner host, one per repository, so the area caches of `scripts/tw-run` outlive a cleaned workspace, and a prebuild started in the background before the stage step. Both are project-owned; the kit adds no setting. Threat model: TM-32 (a build cache kept between jobs).

### Changed
- **`TW_CACHE_ROOT` that cannot be written runs cold, not red.** `scripts/tw-run` falls back to the project's own `.teamwright/cache/<area>` with a warning on stderr.
- **`scripts/tw-test --tree` and `scripts/tw-mutants` keep a `TW_CACHE_ROOT` already set**, so their throwaway copies use the job's cache dir instead of the checkout's.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- An autonomous contour whose hops build from cold: add the `TW_CACHE_ROOT` env and the prebuild step from `docs/usage.md`, *Autonomous runs*.

## [0.19.0] - 2026-11-26

### Added
- **`scripts/tw-doctor.py`, also `tw-install.py doctor`: what the project and its autonomous contour still need** (#31). Read-only. Each requirement is one check, with its state (`ok`, `missing`, `warn`, `unknown` with the reason, `manual`), who fixes it (an agent, the owner, or the owner's decision), why it matters and the exact fix. `repo`: the kit version, git hooks, settings left below the recommended values, gitleaks and the docker images of the areas, and the CHANGELOG's manual steps of each version the project crossed. `contour`: a workflow that asks the router, and in it the kit path, the git hooks step, `allowed_bots`, the CI dispatch on the task branch, an env scrub that breaks docker areas; through `gh`, the model key secret, the labels, branch protection (not available on the plan: TM-16 stays open, said as a decision), an online runner with the workflow's labels, a runner shared with other workflows and their secrets. `runner`, run on the runner host: `TEAMWRIGHT_KIT`, gitleaks, the docker images. `gh` missing gives `unknown`, never `ok`.
- **adopt, status, update and sprint show the gaps, not only "in sync"** (#31). `/teamwright:status` has a doctor row and a contour row, `/teamwright:adopt` lists the checks in its report, `/teamwright:update` runs the new copy's doctor with the version the project had and lists the manual steps of every version it crossed, and `/teamwright:sprint` shows a missing contour check before it offers a sprint.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- An autonomous contour: run `tw-install.py doctor --scope contour` in the project and `--scope runner` on the runner host, and fix what they list.

## [0.18.0] - 2026-11-26

### Added
- **`process.ready.sprint_first`** (default `false`, recommended `true`; #38). Among ready tasks of equal effective priority, the router starts those in the `## Tasks` table of the active sprint file (the highest-numbered `docs/sprints/<N>.md`) first, and says so in the reason. A sprint goal then steers `/teamwright:flow` with no priority edits, and taking a task out of the table undoes it; a higher priority still wins. `tw-next.py --json` reports the active sprint as `sprint`.
- **User-value groups in `/teamwright:sprint`** (#38). `tw-sprint.py --json` gives each candidate a `value`: `feature` (grouped by `design_ref`, then FR-NN, then area), `invisible` (a chore, a follow-up task, a seam only in tests, CI, guards or process) or `owner` (acceptance needs a person or a device), with the reason, and `value_groups` names the invisible tasks other tasks wait on. The goal **user value** shows the value table, asks the goal and whether to freeze the invisible tasks, and writes the sprint file.
- **`scripts/tw-groom.py`: facts about the open backlog** (#26, merged into #38). Read-only, one finding per record with its evidence: possibly done (a later commit names the task), its seam changed, a path in Context gone, no seam, a block already settled, an inherited priority, an old record, a follow-up task too large for one chain, a likely duplicate, a `DEFERRED` task whose `absorbed_by` is `DONE`. Per plan stage: a stage or a release stage with no task, FR-NN with no task, a plan status left at "not started", a milestone stage the plan no longer has. `/teamwright:sprint` shows the findings on each candidate and warns; it never excludes.

### Fixed
- **A seam path starting with a dot lost it** (`.github/workflows/ci.yml` read as `github/workflows/ci.yml`), so `/teamwright:parallel` and `tw-sprint.py` compared such seams by a path that does not exist. Only a leading `./` is dropped now.

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- To let a sprint goal steer the router: `ready.sprint_first: true` with `/teamwright:settings`.

## [0.17.0] - 2026-11-25

### Added
- **The router stops a stage that keeps refusing** (#35). After two `escalate` outcomes in a row for the same task and stage, with no commit on the task since the first (an escalation counts against a batch of one, or the session's current task), `tw-next.py` offers that stage for the task no more: interactively it is an owner decision, a headless job takes the next piece of work, a stage session leaves it out of its candidates, and `/teamwright:blockers` lists it as `refused` with the journal to read. A commit on the task (its record, or a message naming it) lets the stage run again. The router now reads the journal from `TEAMWRIGHT_LOG_DIR` too, like the hooks that write it.
- **`process.flow.max_tasks_per_session`** (default 2, 0 = off; #36). `/teamwright:flow` passes the tasks it has worked on at any stage (`tw-next.py --worked`); once they reach the cap, work on another task is `stop`, and the session ends with a line to continue in a fresh one. A long flow session re-reads its whole context on every turn. **Behaviour change:** a flow session that went on past two tasks now ends there; set 0 to keep the old behaviour.
- **`process.questions.closed_patterns`**: more status words of a closed question, as regular expressions matched at the start of the Status cell in `docs/open-questions.md`.

### Fixed
- **Closed questions in a language other than English were counted as open** (#21, item 7). A Status cell starting with a closed word in English or Russian (`answered`, `closed`, `resolved`, `dropped`, `done`, `закрыт`, `решено`, `снят` ...; whole words, so `решение` stays open), or that is only a link to its decision (`→ decisions.md #N`), is closed for the router, `/teamwright:blockers`, `/teamwright:sprint` and `/teamwright:progress`.
- **Stage sessions that end `Outcome: done` were journaled with no outcome** (#34). The journal reads `done` as `barrier`, and also takes `Outcome: <word>` and `Batch:` from a one-line end block (`Stage: review · Batch: T-3 · Outcome: barrier`). A sentence after `Outcome:` and the word inside prose stay `none`. The stage commands name the four words and say the line ends the message.

### Changed
- **A refused shell write of a task record says how to retry in one step** (#33): the analysis gate names the record files from the command and, for a status or stage it sets, the line to put there with Edit (Write for a new file). Review, verify and validation records keep their message: only their own agent may write them. The role files and `AGENTS.md` state the rule up front: records under `docs/tasks/` are created and changed only with Edit/Write, in every role.
- **The autonomous sketch in `docs/usage.md`** passes `allowed_bots` to `claude-code-action`, because every stage after the first is started by the chain itself. The docs and `/teamwright:blockers` say how to restart a stopped or failed chain (remove `tw:stop` / `tw:failed` and `teamwright`, set `teamwright` again) and why a chain's pull request shows `action_required` (#31, first part).

### What to do by hand
- `/teamwright:update`, then restart Claude Code.
- An autonomous workflow written from the sketch: add `allowed_bots` to the `claude-code-action` step, and keep `.teamwright/logs` (or `TEAMWRIGHT_LOG_DIR`) from job to job so the router sees repeated refusals.
- Closed questions written in another language: add their words to `process.questions.closed_patterns` with `/teamwright:settings`.

## [0.16.2] - 2026-11-01

### Fixed
- **The kit's own scripts pass the narrowed gitleaks template.** Counters and pattern constants such as `tokens = usage(...)` would have stopped a project's first scan; those eight lines carry `# gitleaks:allow`, so the template stays narrow.

## [0.16.1] - 2026-11-01

### Changed
- **Follow-ups live in the task's own record**, `docs/tasks/<ID>.follow-ups/`, not in a shared sprint task, so parallel branches no longer conflict over them. Older `review-follow-up` tasks and `## Follow-ups` sections are still read.
- **A follow-up at Medium or higher waits for the owner's decision.** `/teamwright:sprint` and `/teamwright:blockers` show it; nothing creates a task by itself, because each task costs a full chain. A task made from a follow-up is `P3`, `deploys: false`, `class: from-follow-up`, and its own follow-ups stay lines. A link `-> T-MMM` closes with that task; a link to no task counts as none. Closing by hand: `- [x] ... — closed: <why>`.
- **`/teamwright:sprint` prints the count and the lines needing a decision**, also during a running sprint and without the contour; `--all-follow-ups` lists the rest.
- **Review and verify go on when the context tool is down**, headless too. Where `tools.context` names a provider, review and acceptance records need `context_tool: used` or `context_tool: builtin — <why>` (the gates check it), and `/teamwright:blockers` shows a record that ran without the tool.

### Added
- **`scripts/tw-scan [--strict] [BASE]`**: the pre-commit hook itself over the working tree, through a throwaway index and object directory. The test-writer and the red-tests stage run it before the commit. Exit 3: clean, but by the weaker fallback scanner, in a headless run.
- **Exemptions in the `.gitleaks.toml` template** for a translation key and a test variable: for one rule, on the whole line, so a quoted value stays a finding.
- **`no_checks` on task pull requests**: sprint, blockers and progress say when no CI ran on a chain's branch. `docs/usage.md` has an example step; the kit ships no workflow.

### Fixed
- **"Issue without the label" is not reported for a task already `DONE`.**

### What to do by hand
- Install gitleaks on the runner of an autonomous contour, and add the CI step if your chain's branches run no CI.
- Add the exemptions to an existing `.gitleaks.toml`, if you want them.
- Old lines: after the update `/teamwright:sprint` may list Medium lines from `.follow-ups/` and `## Follow-ups` written earlier. Decide them or close them; lines in `review-follow-up` tasks ask for nothing.
- `review.blocking: high` keeps Medium findings from returning a task: they now wait for your decision instead of growing one shared task.

## [0.16.0] - 2026-11-01

### Added
- **Threat model** (`docs/security/threat-model.md`): assets, actors, trust boundaries for the interactive flow and the autonomous chain, 30 threats each with its control, its test or "no test", a status and the residual risk, two attack trees, and open gaps. `scripts/check-threat-model.py` and `tests/test-threat-model.sh` keep its references to files, code and tests true, and refuse `mitigated` without a test. The defects it found are narrowed below; what stays open is listed there.
- **Metrics: first-pass acceptance** (by task type, with undecided and skipped tasks shown beside the denominator), **cost and tokens per accepted task** (median, p75, the share spent on tasks not `DONE`, with `--prices`), **escaped defects** (`--escape-window-days`, default 30). `docs/process/metrics.md`, section 4.
- **`escaped_from:`**, an optional field in the task template: the task a bug's defect came from. No gate reads it; a field nobody uses prints `no data`.

### Fixed
- **The journal no longer stores a flag, URL or login as a command's "subcommand"** (TM-05): the second word is kept only when it looks like one (letters, digits, dashes, up to 24 characters). `git status` stays; `mysql -p...` is journaled as `mysql`. A short bare token still looks like a subcommand: the row stays `partial`.
- **Writes to the files that define the gates reach a person** (TM-09, TM-10, TM-21): `scripts/hooks/*`, `.claude/settings*.json`, `.claude/agents/*`, `.mcp.json`, `.teamwright/patch-guard.conf`, `.git/config`, `.git/hooks/*`, through Edit, Write or a parsed shell command. `enforce` asks; `dontAsk` and `bypassPermissions` are refused; `gate-first` warns. `tw-install.py`, reading and `git add`/`commit`/`diff` pass. **Behaviour change:** a `claude -p` stage in `enforce` can no longer change these files, and an agent edit of a role file or `patch-guard.conf` now prompts.
- **Agents cannot use the human exits around git hooks** (TM-12, TM-13), in every mode: push overrides in a command, `core.hooksPath` by `git config`, `git -c` or `GIT_CONFIG_*`, removing `TEAMWRIGHT_PAUSE`. New deny rules carry the plain forms and are merged on update. `pre-push` ignores `TEAMWRIGHT_ALLOW_PUSH` when `CLAUDECODE` is set. **Behaviour change:** the override works only from a person's own terminal; `/teamwright:flow` reports a pause and a person removes the file.
- **The autonomous example enables git hooks** on a fresh checkout (`scripts/install-hooks.sh`). The kit ships no workflow, so a chain gets this by adding the step. All of these stay `partial`: a script file is not seen, and `--no-verify` still skips the hooks.

## [0.15.1] - 2026-10-31

### Fixed
- **`/teamwright:blockers` says why a chain stopped**: a stop comment that only points back now brings the text of the last run report (the secret found, the question), which also sets the item's class.
- **A task held behind an overlapping one (`tw:wait`) or just taken by the dispatcher (`tw:start`) is no longer `stalled`**: restarting it by the label, as `stalled` advises, was wrong.

## [0.15.0] - 2026-10-31

### Added
- **`/teamwright:sprint`** forms a sprint for the autonomous contour (`scripts/tw-sprint.py`): candidates with their dependencies, overlapping seams and what could stop a chain, excluded tasks with the reason, warnings about unpushed commits and a task `IN_PROGRESS` on the default branch. On the owner's "yes" it opens the Issues and sets the label; without `--start` nothing starts. While the current sprint is not finished (an open labelled Issue or an open pull request from a task branch), it forms no new one and creates nothing, unless the owner decides to add to it.

## [0.14.2] - 2026-10-31

### Fixed
- **`/teamwright:blockers` no longer leaves answers and merge records only on the local machine**: the merge step pushes on the owner's "yes" and checks the branch is level with the remote; for answers it asks and recommends the push where the autonomous queue runs.

## [0.14.1] - 2026-10-30

### Added
- **`/teamwright:blockers` walks a waiting pull request through to the merge**: checks and diff against the task's acceptance, the owner's "yes", the merge, then the task records. Nothing is merged without the owner.

## [0.14.0] - 2026-10-30

### Added
- **`/teamwright:progress` and `/teamwright:blockers` read the autonomous queue on GitHub** (`scripts/tw-github.py`, read-only, through `gh`). A task handed to a chain lives in an Issue, a run and a pull request, outside the repository, and a chain that ended or died was visible nowhere. Now Issues labelled `teamwright` have a state: queued, running, stalled (a stage label and no run alive), stopped, failed, finished. `/teamwright:blockers` lists stopped, failed and stalled chains and pull requests from `task/T-NNN`; `/teamwright:progress` shows the whole queue. When GitHub cannot be read both say so instead of showing an empty queue.

## [0.13.1] - 2026-10-24

### Added
- **`/teamwright:update` — the plugin and the project's kit in one step.** A plugin update alone changed nothing in the project: the hooks, roles, process docs and scripts there are the kit `apply` wrote, and the owner had to find the new copy and run the installer from it. `tw-install.py update` updates the marketplace and the plugin for the project's channel (`teamwright@teamwright`, or `teamwright@teamwright-next` when the project enables it) through `claude plugin`, finds the copy Claude Code installed for this project (`installed_plugins.json`: this project's install, else local, else the user's), and runs `plan` — or, with `--apply`, `apply` — from that copy, not from the one the session loaded; `--no-fetch` skips the plugin update. The command shows the plan, applies on the owner's yes, commits the kit files and says to restart Claude Code. Tests in `tests/test-tw-update.sh`.

### Fixed
- **A worktree is no longer held by another task's `IN_PROGRESS`.** The rule "one task `IN_PROGRESS` per working tree" counted every record on the branch, and a branch cut from main carries the other tasks' records as they were: one task `IN_PROGRESS` in the main tree made every `tw/<ID>` worktree whose task had finished its analysis wait for it (`wip_waiting`) and end `idle` - with `/teamwright:parallel auto`, every worktree at once. In a per-task worktree the rule, and the "uncommitted changes belong to one active task" check, now look at the worktree's own task only; the main tree is unchanged. Tests in `tests/test-tw-worktrees.sh`.

### Security
- **`/teamwright:parallel auto` sessions may not push, merge or call `gh`**: the default `TEAMWRIGHT_CLAUDE_ARGS` add `--disallowedTools "Bash(git push:*) Bash(git merge:*) Bash(gh:*)"`; merging stays with the main session.
- **`/teamwright:parallel` pre-approves `git -C <path> rebase` only**, not any `git -C` or `git rebase` command.
- **`SECURITY.md` lists what runs without a prompt**: the commands skills pre-approve, the project config that runs as code (`config.yml`, `progress.json`), headless parallel sessions, autonomous CI runs.
- CI: actions pinned by commit SHA, the gitleaks download checked against its SHA-256, and a check that no name from the `PRIVATE_NAMES_RE` secret appears in the tree or recent commit messages. The autonomous-run example in `docs/usage.md` pins its actions too and warns that task records and issues are model input.

### Changed
- `/teamwright:update` and `tw-parallel.py` use one variable for the Claude Code binary, `TW_CLAUDE`.
- Documentation brought up to date: the command and hook counts and lists (README, `docs/README.md`, `CLAUDE.md`, `CONTRIBUTING.md`), `parallel auto` in the commands table, the process settings in the glossary and `docs/usage.md`, requirements and `/reload-plugins` in the quickstart, `stage-protocol.md` in the reading order, the project status, the `tw-parallel.py` variables in `docs/process/plugin.md`; this changelog states its format.

## [0.13.0] - 2026-10-24

### Added
- **`/teamwright:parallel auto`: the orchestrator runs tasks in parallel itself.** Until now parallel work meant the owner opened a session per worktree; the orchestrator could not even call `/teamwright:parallel` (it was owner-only), and red-tests or implement held one task `IN_PROGRESS` per tree while nine analysed tasks waited. Now `parallel` is open to the model, and `auto` analyses the next batch in the main tree, plans disjoint seams, starts the worktrees, prepares their index, launches their stages headless, watches, merges each approved task (rebase, gate in the worktree, fast-forward) and starts the next — owner decisions are collected, not asked. A stage session that leaves analysed tasks waiting with `batch.parallel` above 1 goes to `parallel auto` (`stage-protocol.md` §3).
- **`tw-parallel.py prepare <ids>`** — the context tool's index per worktree: Serena's `.serena/cache` copied from the main tree, then `serena project index` refreshes what differs (`TW_CONTEXT_INDEX_CMD` overrides the command). A worktree that cannot index is reported and not launched.
- **`tw-parallel.py launch <ids>` / `run <id>`** — in the worktree, ask the router; while `headless.run`, run `claude -p <headless.prompt>` (one stage per session, a fresh context) and ask again; stop at `CODE_COMPLETE`, an owner decision (`escalate` with the reason), `TEAMWRIGHT_PAUSE`, two stages that moved nothing (`stuck`) or `TW_PARALLEL_MAX_STAGES` (12). At most `batch.parallel` at once. State and log: `.teamwright/parallel/<ID>.json`, `.log`; `status` shows them. Command: `TW_CLAUDE` (default `claude`) with `TEAMWRIGHT_CLAUDE_ARGS` (default `acceptEdits`, the tools a stage needs, the autonomous-run note). Tests in `tests/test-tw-parallel.sh`.
- `.teamwright/parallel/`, `.serena/cache/` and `.serena/logs/` are gitignored by the installer, so a worktree's copied index does not look like uncommitted work.

## [0.12.2] - 2026-10-24

### Fixed
- **Stage sessions check the context tool before any role.** The check that the configured context tool (Serena, a code graph, docs) is connected was step 0 of `/teamwright:flow`; when the lifecycle moved into the stage commands it was not carried over, so `/teamwright:analyze`, `red-tests`, `implement`, `review`, `verify` and `/teamwright:router` spawned roles without it, and the roles read code with grep. Now `stage-protocol.md` §0 (and every stage command and the router) checks that the provider from `tools.context` is in the session and answers one cheap call, re-indexes a stale index, and spawns no role until it does: interactive — the owner restarts the server or answers `continue` to use the built-in search; headless — the session ends with `Outcome: escalate`. `/teamwright:flow` does the same instead of falling back silently.
- **Every role is told which code search to use.** Each role's spawn prompt starts with a code-search line taken from `tools.context` (Serena: `find_symbol`, `find_referencing_symbols`, `get_symbols_overview`, `search_for_pattern`; grep and reads only for non-code text or where the tool misses) — role files edited by hand keep their own tools section, and the prompt still carries it.
- **`stages.<stage>.batch` says what it is.** `/teamwright:settings` now states that a stage's batch is taken one after another in one session, not at the same time (`batch.parallel`), and that red-tests and implement keep one task `IN_PROGRESS` per working tree.

## [0.12.1] - 2026-10-24

### Fixed
- **`/teamwright:settings` offers every key.** It offered only the keys whose default differs from the recommendation, in one question block of at most four questions with the five stage models first — so the stage batches, `batch.parallel`, `test_guard` and `router.select` were never offered, and most keys never fit. Now the skill shows the whole table, asks which groups to change, then asks up to four keys per call for each chosen group; the stage models are one question with ready sets.

### Changed
- **Neutral examples in comments, tests and the changelog** (`T-12`, `task/T-12-run3`). No behaviour changes.

## [0.12.0] - 2026-10-24

### Added
- **Stages: the lifecycle runs one stage per session when you want it to.** Until now `/teamwright:flow` drove a task through analysis, red tests, implementation, gate, review and verification in one session: an autonomous job that was cut lost the whole task, and the context grew with every role. The lifecycle is now five stages — **analyze** (ready `TODO`, `ANALYSIS`, `VERIFY_FAIL` → `IN_PROGRESS`), **red-tests**, **implement** (green tests, the test-writer's failure-branch bite and `tw-mutants`, `tw-gate --for-task` + `tw-gate <area>`, technical-writer, commit, `IN_PROGRESS → NEEDS_REVIEW`; a failed check is fixed in the same session), **review**, **verify** — and push (DRAIN) stays a separate owner decision. New commands: `/teamwright:analyze`, `/teamwright:red-tests`, `/teamwright:implement`, `/teamwright:review`, `/teamwright:verify` run a named stage and first ask the router, refusing with the right command when the task is at another stage (`/teamwright:implement T-12` on a task without red tests → `/teamwright:red-tests T-12`); **`/teamwright:router`** asks the router and runs exactly one stage, then stops at the barrier. `/teamwright:flow` stays, as a loop of router steps in one session; its lifecycle text moved into the stage commands, and its resume heuristic into the router.
- **The `stage:` task field** (`red-tests | implement`, the sub-stage of `IN_PROGRESS`), written by the stage that finished its work and committed with it. The router checks it against the evidence (`## Tests` filled = the red tests are written; analysis complete): a field behind the evidence wins (`red-tests` with the tests filled — a send-back to the tests), a field ahead of it loses (`implement` without tests → red-tests), with a warning; a task without the field (started by an older flow) is routed by the evidence. `IN_PROGRESS` may now cross a session boundary when its stage is recorded and the tree is clean (`lifecycle.md`, `sessions.md`, `AGENTS.md`). Task template: a `stage: ""` line.
- **Stage gate** (analysis gate, check 4): entering `IN_PROGRESS` sets the stage in the same edit (`red-tests` from `TODO`, `ANALYSIS`, `VERIFY_FAIL`; a send-back may set `implement`), the field only moves `red-tests → implement` (back to `red-tests` from implement, or when review or verification return the task), is never removed from an `IN_PROGRESS` task, `stage: implement` needs `## Tests` filled, and `IN_PROGRESS → NEEDS_REVIEW` needs `stage: implement`, the tests and — for a task that changes code (`_task.code_changed`: a commit naming the task, or a tracked uncommitted change, touches a code file) — the `### Failure branches` table: only the implement stage hands a task to review. Shell rewrites of `stage:` in a record are refused like `status:`, recognised by the values too. Tests in `tests/test-analysis-gate.sh`.
- **Router: stages, per-stage batches and thresholds, candidates, models, headless output** (`scripts/tw-next.py`). Every task-bound decision carries `stage`; the output adds `batch` (the router's default) and `batch_cap`, `candidates` for the chosen stage — every waiting task in router order with priority, effective priority, how many tasks it unblocks, `depends_on`, seam paths and the areas they fall in, size hints, the candidates it `overlaps` (tw-parallel.py's seam rule) and those it depends on — so a session picks its batch without reading task files; `stages` (per stage: waiting, due, why), `work_available` (the one predicate for "what runs" and "nothing to do"), `model`, `command`, `select` and `headless` (`run`, `prompt`, `model`, a note) for one stage per CI job. `--stage S [--task IDS]` answers a stage command (`request`: ok, batch, candidates, hint; an explicit stage ignores `min`). New settings, validated by the installer: `process.stages.<stage>.batch` (1–10, default 1), `.min` (1–10, default 1) and `.max_wait_hours` (0–168, default 0) — a stage that is not due (fewer than `min` waiting, no P0/P1 task, the oldest younger than `max_wait_hours`) moves behind the due work, and runs when nothing else is due; `process.models.<stage>` (`opus`, `sonnet`, `haiku`, `fable` or a `claude-…` id; unset = the role files' `model:`), passed as the agent tool's `model` on the stage's role spawns; `process.router.select: script | agent` (default `script`: the script selects and counts, the session picks the batch from the candidates; `agent`: the session reads the task records itself — more tokens, for records the script cannot read). Defaults behave as before stages. Tests in `tests/test-tw-next.sh` (stage field vs evidence, legacy tasks, resume rules, thresholds, batches, candidates, requests, models, headless) and `tests/test-installer.sh`.
- **The journal records the stage and the chosen batch**: `outcomes.jsonl` gets `stage` (from a `Stage: analyze|red-tests|implement|review|verify|flow` line), `batch` and `batch_reason` (from `Batch: T-3 T-7 - <why>`). Tests in `tests/test-journal.sh`.
- **Tokens per stage.** `Stop` and `SubagentStop` lines in `outcomes.jsonl` carry `tokens`: the model usage of the agent's transcript so far, per model (`input`, `output`, `cache_read`, `cache_write`) — the session's own lines from `transcript_path` (sidechains left out), a subagent's from `agent_transcript_path`; a message the transcript repeats per content block is counted once, and the transcript is read incrementally (offset under `.teamwright/logs/.tokens/`). `teamwright-metrics` adds **per stage** (`journal.stages`, a *Per stage* table in Markdown): sessions grouped by the stage they declared, duration, tool calls of every agent, outcomes, tasks taken, tokens (per session, per task, per model) and, with the new `--prices <json>` ($ per million tokens per model regex), a cost; a session that sent no tokens is `no data`, never 0. `/teamwright:improve` reads it as a signal (model or batch per stage). `docs/process/metrics.md`, `gates.md` (journal). Tests in `tests/test-journal.sh`, `tests/test-metrics.sh`.
- **Review gate check 7: one reviewed task spawns at most two new tasks** (`lifecycle.md` §6 — until now only a line in the review skill). A new `docs/tasks/<ID>.md` created while the session's latest spawn by its main agent is a `code-reviewer` for task R counts toward R's review (the reviewer's rca task and the orchestrator's follow-up task alike; a later spawn of another role closes the window); the third is refused with the exit — add to an existing record, one umbrella task, or ask the owner. Gate-first warns. Limit `TEAMWRIGHT_REVIEW_NEW_TASKS` (2); ledger `.teamwright/sessions/<R>.new-tasks.jsonl`. `gates.md`, the review skill. Tests in `tests/test-review-gate.sh`.
- **The recommended models per stage and stage thresholds are offered.** `tw-next.py --json` reports `recommended` (`_config.PROCESS_RECOMMENDED`, now with `stages`: batch 1, min 1, max_wait_hours 0 per stage, beside the models analyze/implement/review/verify `opus`, red-tests `sonnet`). adopt and init ask about the models and thresholds in their settings block, `/teamwright:settings` shows the recommended column from it and offers the keys still at a different default, `/teamwright:status` names them. Tests in `tests/test-tw-next.sh`.
- `tests/test-usage-example.sh`: the autonomous-run workflow in `docs/usage.md` is parsed (PyYAML, or a subset parser where it is missing), its route step is run against a real project (`tw-next.py --json`, the `headless` and `reason` fields it reads, `run=false` with nothing to do), every `steps.route.outputs.*` another step reads is printed, the dispatched file is the one the docs name, and the `claude` flags exist when the CLI is installed. It found a real error: `run: echo "router: …"` is not valid YAML — the step now passes the reason through `env` (also no template expansion inside the shell).
- **Release channels: stable and experimental.** The branch `next` is published as a second marketplace, `teamwright-next` (`/plugin marketplace add smykov/teamwright#next`, `/plugin install teamwright@teamwright-next`); it carries no version, so every pushed commit is an update. `scripts/check-versions.py` (in `make lint`, and `make release-check`) applies the rule by the marketplace name, not the branch: `teamwright` — the versions agree and have a changelog section (unchanged), `teamwright-<channel>` — no version anywhere. The installer records a channel kit's version as the 12-hex commit Claude Code computes (from the git checkout, or `installed_plugins.json` for an installed copy), and enables its channel in `.claude/settings.json` only when no other channel of teamwright is enabled there or in `settings.local.json` — two enabled copies with one name do not mix. README (Channels), CONTRIBUTING (Branches and channels), `docs/usage.md`. Tests: `tests/test-release-check.sh`, `tests/test-installer.sh`.

### Changed
- **`resume` means unfinished work in the tree**: tracked changes, or a session that ended `interrupted`. A current task on a clean tree no longer forces `resume`: its stage is recorded and committed, and it is routed to that stage (`continue`). In `IN_PROGRESS` the router's role follows the stage (test-writer at red-tests, developer at implement). `tests/test-tw-next.sh` updated.
- `docs/process/sessions.md` §8 (stages, the stage field, selection, batches, thresholds, models, the stage-command protocol, autonomous runs), §5 (model per stage); `lifecycle.md`, `gates.md`, `plugin.md`, `AGENTS.md`, the flow, parallel, settings and status skills, `design-decisions.md`, `docs/usage.md` (an example workflow, one stage per job) and the README describe it.
- `tw-next.py` no longer prints a `BrokenPipeError` when its reader stops early (`| grep -q`).

### Fixed
- **Router: only a linked worktree is a per-task tree.** An autonomous run checks out the whole project on a task branch (`task/T-12-run3`); the router took the branch name for a parallel worktree of T-12, refused verify for it ("merge it from the main tree") and did not see the other task of the batch. The per-task view now needs a linked worktree (its git dir differs from the common dir).
- **Session check: a plugin loaded from a directory.** `claude --plugin-dir` and the Agent SDK load the plugin without the registry, so the SessionStart check told an autonomous session the plugin was not installed. `TEAMWRIGHT_PLUGIN_DIR` names that directory; the check takes the plugin from there.
- **Headless: one owner decision no longer stops the chain of jobs** (roast B1). Owner decisions (a `BLOCKED` question, an escalated review, `NEEDS_OWNER`) come before new work in the router's order, and `headless.run` was false for any `decide` — one open question stopped every autonomous job although `work_available` was true. `headless` now takes the first piece of work in router order and lists the pending decisions (`decisions`, also top level); `run` is false only when no work is left, the team is paused, the tree holds uncommitted changes of no task, or a pass ended. A `start` with `process.autonomy.start: ask` is skipped (nobody answers the start question in CI; `run=false` with that reason when nothing else is left), and `headless.prompt` carries no task ids: the stage session asks the router and picks its batch from the candidates, within the stage's cap. The interactive answer is unchanged. Tests in `tests/test-tw-next.sh` (*headless*), `tests/test-usage-example.sh`.
- **Gate evidence survives a job boundary** (roast B2). The review gate needed `.teamwright/sessions/<ID>.reviews.jsonl` and the reviewer's spawn in `tools.jsonl`, the verify gate `<ID>.verify.jsonl` / `<ID>.validation.jsonl` — all local and gitignored, cleaned by every CI checkout: a job cut after the reviewer's APPROVE (or the validator's PASS) was committed but before the status move made the next job's gate refuse, and the router sent the same stage again, forever. When a gate lets a review, verify or validation record through it now also writes a **stamp** next to it, `docs/tasks/<ID>.<reviews|verify|validation>/<n>.gate.json` (writer's session, agent and type, round, verdict, kind/result/commit, whether the reviewer spawn was journaled, the record's sha256), committed with the record; a status move on a checkout without the task's ledger checks the stamp. A record changed after its stamp does not count; only the gates write stamps (state guard, the gates' shell checks); the trade-off — committed and reviewable, but no more tamper-proof than the local ledgers — is in `gates.md`, *Gate stamps*. `docs/usage.md`: the example workflow checks out with `clean: false`, caches `.teamwright/logs` (per-stage tokens, outcomes; the ledgers in `.teamwright/sessions` deliberately not), creates `wip/teamwright` when it is missing, and stops the chain when a stage made no new commit. Tests in `tests/test-review-gate.sh`, `tests/test-verify-gate.sh` (*B2*), `tests/test-usage-example.sh` (cache, branch, the no-commit guard run).
- **The `stage:` field can send a task back to red-tests** (roast M1). The router trusted `## Tests` being filled over the field, so `stage: red-tests` set by review or verify ("the tests themselves are wrong") was routed to implement, where the stage gate then refused `NEEDS_REVIEW` — a path to ESCALATE. The field now wins when it is behind the evidence; the evidence wins only when the field is ahead of it (`implement` without tests), with a warning. Tests in `tests/test-tw-next.sh` (*stages*).
- **The stage gate is no longer opt-in or evidence-free** (roast M2). `TODO → IN_PROGRESS` went straight to `implement`, a record without the field was never checked, a send-back could clear it, `→ implement` passed with `## Tests` empty, `perl -pi -e 's/red-tests/implement/'` named no key and passed, and `failure_branches` was computed but never checked. Now: a stage is required on entering `IN_PROGRESS` (`red-tests` from the pre-analysis statuses), never cleared, `implement` needs `tests_written`, `NEEDS_REVIEW` needs `stage: implement` + tests + the failure-branch table when the task changes code, and shell rewrites are recognised by the stage and status values. A task started before stages sets `stage: implement` with its move to review. Gate-first warns, enforce blocks. The demo walks the stage field and shows the failure-branch denial. Tests in `tests/test-analysis-gate.sh` (*4. the stage field*), `tests/test-demo.sh`.
- **A task that deploys is verified after DRAIN, and the push decision exists on a wip branch** (roast M3). The router offered verify for a `CODE_COMPLETE` task with `deploys: true` before its code was pushed, and in CI counted unpushed commits against the `wip/` branch's own upstream — always 0 after the job's push, so no push decision ever came up. Verify for such a task is now offered only once its last code commit is on the delivery branch (`origin/HEAD`, else `origin/main` / `origin/master`; without a remote nothing waits); the push reason names the tasks waiting for it. Off the delivery branch, unpushed commits are counted against it (`state.delivery_ref`). `docs/usage.md`, `sessions.md` §7–§8, `plugin.md`. Tests in `tests/test-tw-next.sh` (*M3*).
- **The router's answer fits a stage session** (roast M4). On a project with 116 tasks `tw-next.py --json` printed 183 KB, with `request` and the candidates last — cut off in a truncated preview — and every stage command also read `sessions.md` §8 (21 KB): the token saving of script selection was eaten by the reading. New `--brief` (implies `--json`): `request` first, the action, stage, batch, model, command, compact candidates (at most max(8, 2 × the batch cap), overlaps among the shown ones, `candidates_total`), per-stage counts, `counts` by status, decisions, warnings, headless, alternatives, settings, a compact state — no task list; about 5 KB for 120 tasks. The full JSON puts `request` first and no longer lists closed tasks (DONE, DEFERRED) in `tasks`; `counts` counts every status. The stage commands, `/teamwright:router` and `/teamwright:flow` ask with `--brief` and read the new **`docs/process/stage-protocol.md`** (under 4 KB: ask, choose the batch, per task, end block); `sessions.md` §8 keeps the long explanation and links to it. Tests in `tests/test-tw-next.sh` (*M4*: size, order, closed tasks, the skills).
- **Router: a plugin updated without `apply` no longer misroutes silently** (roast M5). The router preferred the project's installed `_task.py`; one from before 0.12 has no `tests_written` / `task_stage`, so every `IN_PROGRESS` task went to red-tests without a word. Every helper the project's copy lacks is now taken from the plugin's copy (as `_config` already was), and `warnings` names the drift and `tw-install.py apply`. `tw-progress.py` and `tw-blockers.py` share the loader. `plugin.md`. Tests in `tests/test-tw-next.sh` (*M5*).
- **Explicit `--task` ids are capped and checked** (roast M6, minor 4). A stage command with named tasks ran all of them, past the stage's batch, in the given order. The router now puts a named task after the one it depends on, keeps at most `process.stages.<stage>.batch` (the rest is left for the next session, with a warning), and names pairs whose seams overlap (`request.warnings`). With B1 (prompt without ids, a start that asks the owner skipped) and B2 (the usage example creates `wip/teamwright`) this closes M6. Tests in `tests/test-tw-next.sh` (*M6*).
- **Work in progress stays bounded with analyze batches** (roast m1). With `stages.analyze.batch` above 1 an analyze session moved every task of its batch into `IN_PROGRESS`, although one `.teamwright/current-task` per tree serves one at a time, and `sessions.md` §3 said "the next task starts when the previous one reached a barrier". Analysis may still run ahead, but an analysed task waits in `ANALYSIS` while another task of the tree is `IN_PROGRESS`: the router does not offer it (`state.wip_waiting`; an explicit `--task` is refused with the reason). Send-backs are not held. `sessions.md` §3 and §8, `lifecycle.md`, the analyze skill, the stage protocol. Tests in `tests/test-tw-next.sh` (*m1*).
- **`max_wait_hours` fires for an uncommitted record** (roast m2). A waiting task's age came only from its record's last commit, so a record with its move not yet committed never aged and `max_wait_hours` never fired; it now falls back to the file's modification time. Documented: thresholds hold a stage back, they do not rank due stages by queue length (`sessions.md` §8, `plugin.md`). Tests in `tests/test-tw-next.sh` (*m2*).
- **Review gate check 7 cannot be bypassed through the shell** (roast m3). A task record created by a shell command without `status:` passed the analysis gate's shell check, and the review gate only counted records created by Edit/Write — the bypass was two commands. Now the analysis gate refuses any shell write that creates or replaces a task record (`>`, `tee`, `cp` / `mv` / `install` onto it), and the review gate counts again, by git, when the reviewed task's status leaves `NEEDS_REVIEW`: every record added in a commit since the reviewer's spawn, or new in the tree since then. `gates.md`. Tests in `tests/test-review-gate.sh` (*m3*), `tests/test-analysis-gate.sh`.
- **Only `<ID>.md` is a task record** (roast m5). A side file such as `docs/tasks/T-089.history.md` was parsed as a task (id `T-089.history`) by the router, the progress report, the parallel and process scripts and `tw-req`, and its path matched the gates' task-record pattern. Every reader now takes `docs/tasks/<ID>.md` with `<ID>` matching `TEAMWRIGHT_TASK_ID_RE` (`_task.is_task_file`, `_hookio.TASK_FILE_RE` and the review/verify/validation patterns). Tests in `tests/test-tw-next.sh` (*m5*).
- **The journal takes the end block's `Stage:` and `Batch:`** (roast m6). The Stop hook took the first `Stage:` / `Batch:` line of the final message, so a message that quoted the router's answer or an earlier step above its own end block was journaled under the wrong stage. It now takes the last. Documented why a flow run is journaled as `flow` (one session, cumulative tokens, no boundary between its stages: per-stage numbers come from stage sessions). `sessions.md` §2, `journal.sh`. Tests in `tests/test-journal.sh`.
- **Session check: a plugin directory still has a version** (roast m7). With `TEAMWRIGHT_PLUGIN_DIR` set the check skipped the registry and with it the version comparison, so an autonomous run on an old plugin checkout against newer project files said nothing. The directory's version — `plugin.json` `version`, else its git commit (12 hex, as Claude Code versions a channel build) — is compared with `@kit` like the registry's; a channel build (a commit, no number) is reported when it differs. `docs/usage.md`, `gates.md`. Tests in `tests/test-session-check.sh`.
- **`process.router.select: agent` changes what the router prints** (roast m8). The setting was only reported: the router listed candidates and a batch either way, so "agent mode" was the script's choice with extra reading. With `agent` the router now leaves `candidates` and `batch` empty (also in `request`, unless `--task` names the tasks) and `command` carries no ids; it still decides pause, resume, the stage and whether there is work. `sessions.md` §8, `plugin.md`, the stage protocol. Tests in `tests/test-tw-next.sh` (*m8*), together with the tests listed under each finding above.
- **An approval cannot be copied to another task** (second roast N1). Copying T-1's `reviews/1.md` and `1.gate.json` into `T-2.reviews/` let T-2 move to `CODE_COMPLETE` with nobody reviewing it — on a fresh checkout, and also with a local ledger (it has no entry for T-2, so the stamp stood in): the stamp did not say which record it belongs to, and the gate never read the record's `task:`. Stamps now carry `task`, `path` and `round` and count only for that record; the review gate refuses a review record whose `task:` is not its directory's task when it is written and at the status move, and the verify gate checks an acceptance record's `task:` at `DONE` (verify records already were). `gates.md` (review check 1–2, *Gate stamps*). Tests in `tests/test-review-gate.sh`, `tests/test-verify-gate.sh` (*N1*).
- **A stamp is no way around a local ledger, and nobody but a gate writes one** (second roast N2). A stamp counted whenever the ledger merely lacked that round, so a record and stamp written by `python3` passed on the machine that has the ledger; piping a crafted payload into `scripts/hooks/review-gate.sh` produced a genuine-looking stamp with `spawned: true`; and `cd docs/tasks && cp …`, `printf > 1.gate.json` after a `cd`, `git checkout|restore -- <record>`, `rsync` and `dd of=` got past the shell check. Now: the stamps are consulted only when this checkout has no ledger of that kind for the task at all (a fresh clone) — where it exists it alone decides, as in 0.11 — and a stamp's `spawned: true` stands in for the journal only then; the state guard refuses running a hook (`bash scripts/hooks/…`, `./scripts/hooks/…`, `cd scripts/hooks && …`, an interpreter importing `_hookio`); the review gate refuses any shell write into a review, verify or validation record directory or a stamp (`_hookio.shell_writes_records`: follows `cd`/`pushd`, redirects, `cp`/`mv`/`install`/`rsync`/`ln` including a directory copied into `docs/tasks/`, `rm`, `dd of=`, `sed|perl -i`, `tar|unzip` into them, `find -delete|-exec`, `git checkout|restore|mv|rm`, `git stash pop|apply` and `git apply|am` of changes touching them, `sh -c`, and python/node/perl/ruby one-liners that name them and write — best effort, documented); the analysis gate also refuses putting back an old version of a task record (`git checkout <rev> -- <record>`, `git restore`, `git stash pop|apply`, `git apply|am`), `dd of=` and interpreter one-liners that write one; and the git `pre-commit` hook refuses a staged new or changed stamp that matches no line of the task's local ledger, where that ledger exists. `gates.md` says plainly that stamps are not signed and what limits a forged one. `docs/usage.md`: the example workflow caches `.teamwright/logs` only — a cache restored from an older job would hold a task's ledger without the round a cut job wrote and refuse it. Tests in `tests/test-review-gate.sh`, `tests/test-verify-gate.sh`, `tests/test-pre-commit.sh`, `tests/test-analysis-gate.sh` (*N2*), `tests/test-usage-example.sh`.
- **Install drift stops autonomous runs; a process document missing the kit's sections is a conflict** (second roast N3). The router warned "install drift: _task.py predates the plugin" but `headless.run` stayed true, so CI ran the new stage commands on 0.11 hooks — no stage gate, no stamps. `tw-next.py` now also compares the project's `scripts/hooks/_hookio.py` with the plugin's (public helpers it lacks, read with `ast`) and the `@kit` version in `installed.json` with the plugin's; any drift is listed in `install_drift` and the warning, and `headless.run` is false with the reason. And `tw-install.py apply` on a 0.11 project kept a locally edited `docs/process/sessions.md` (no stages section) as `kept-local` and reported "0 conflicts": a locally edited `docs/process/*.md` that lacks headings of the kit's version is now a **conflict** naming them (merge, then `apply --accept`). `plugin.md`, `docs/usage.md`. Tests in `tests/test-tw-next.sh`, `tests/test-installer.sh` (*N3*).
- **A squash merge of `wip/teamwright` is a delivery; the delivery remote need not be `origin`** (second roast N4). The M3 check used ancestry, so after a squash merge (or a rebase) of the `wip/` branch into main its tasks were never seen as delivered — no verify for a task that deploys, and the push decision stayed forever — and a remote not named `origin` meant no delivery branch at all. A task's code now counts as delivered when its last code commit is on the delivery branch, or its changes are: the same patch id (`git cherry`: rebase, cherry-pick), or every file the commit touches has there its content in the commit or at `HEAD` (squash); unpushed commits on a `wip/` branch are counted the same way. The delivery remote is the current branch's upstream remote, else the only remote, else `origin`. `docs/usage.md` says to merge or reset `wip/teamwright` after a delivery; `plugin.md`, `sessions.md`. Tests in `tests/test-tw-next.sh` (*N4*: squash, cherry-pick, a remote named `upstream`).
- **A record write that never lands leaves no evidence** (second roast, minor). The review and verify gates wrote the ledger line and the stamp in `PreToolUse`, before the write; a write another hook then refused, the person cancelled or that failed left an orphan stamp (and a ledger round) that blocked `DONE` ("written but its file is gone"), and agents cannot remove either. The gates now keep the line and stamp pending (`.teamwright/sessions/.pending/`) and write them in `PostToolUse` when the record on disk is what they checked; `.claude/settings.json` registers both gates for `PostToolUse` on Edit|Write (merged by `tw-install.py apply`). A stamp without its record is ignored and removed. `gates.md` (*Gate stamps*), the demo. Tests in `tests/test-review-gate.sh`, `tests/test-verify-gate.sh`.
- **A trivial change to code needs no failure-branch table** (second roast, minor). A version bump or a typo fix in code (`analysis: skipped:trivial`) could not reach `NEEDS_REVIEW` without a `### Failure branches` table — there is no failure branch to break. The stage gate now skips that requirement for `analysis: skipped:trivial` (never on an rca task, as for the analysis exit); `## Tests` is still required. `gates.md` (analysis gate check 4), `lifecycle.md`, `sessions.md`, the implement skill. Tests in `tests/test-analysis-gate.sh`.
- **Records approved before 0.12 count on a fresh checkout** (second roast, minor). A review, verify or acceptance record written by a 0.11 kit has no stamp, so on a fresh checkout (CI) a task approved or accepted before the upgrade could not move on. Such a record now counts when it was last changed in a commit before the one that moved `.teamwright/installed.json` from a pre-0.12 kit to a stamping one (0.12.0 or later, or a channel build) and the working copy is that version (`_hookio.legacy_record`); a record without a stamp committed after the upgrade, edited since, or in a project installed at 0.12 from the start is not. `gates.md` (*Gate stamps*, *Known limitations*). Tests in `tests/test-review-gate.sh`, `tests/test-verify-gate.sh`.
- **`--brief` carries `state.wip_waiting`** (second roast, minor). The analyze skill reads which analysed task waits for which `IN_PROGRESS` one from `state.wip_waiting`, but `--brief` — what stage sessions read — left it out of its compact state. `plugin.md`. Tests in `tests/test-tw-next.sh` (*m1*).
- **An approval from before a `VERIFY_FAIL` does not carry over** (found in an autonomous run). A task that failed verification went back through analysis and, with no code change, flow moved it `NEEDS_REVIEW → CODE_COMPLETE` on the review round written before the failure; the review gate let it through. The gate now compares the latest review record with the task's latest failed check (a `FAIL` verify or acceptance record, by the commit that added it, else the file time) and asks for a fresh round. Tests in `tests/test-review-gate.sh`.
- **Verify and acceptance records stay append-only in `gate-first` too** (found in an autonomous run). A validator edited its verify record after writing it; in `gate-first` the gate only warned, and the edited record kept no stamp and no ledger line. Editing or overwriting an existing verify or acceptance round is now denied in every mode. Tests in `tests/test-verify-gate.sh`.
- **`tw-gate`: the temporary index keeps the index's mtime.** The tree id of a dirty working tree was computed on a copy of the index with a fresh mtime, which switched off git's "racy git" re-check: a same-size edit in the second the index was written could look unchanged and reuse the previous PASS. The copy now keeps the original mtime (`cp -p`). Seen once as a flaky `tests/test-tw-gate.sh` run in CI.

## [0.11.0] - 2026-10-24

### Added
- **`scripts/tw-gate <area> [--fresh]`, installed into projects: the full gate once per state of the code.** In an autonomous run a small task took about 90 minutes, and its ten-minute area gate ran five times on the same code — twice by the developer (it cut the output with `tail -8` and had to run it again to see the result), then by the flow's Gate step, the code-reviewer and the task-validator. tw-gate runs what the role files name as the gate (the area's `generate_command`, then its `gate_command` through `scripts/tw-run`, or the top-level `gate_command` as written), writes the whole output to `.teamwright/logs/gate/<area>-<time>-<commit>.log` (`$TEAMWRIGHT_LOG_DIR` respected), records the run in `<area>.json` and `runs.jsonl` (area, head, clean, tree, exit, duration, times, log, command), and prints PASS/FAIL, the exit code, the duration, the last 30 lines of a failure and the log path; its exit code is the gate's. A PASS is reused when the working tree has the same content (a git tree id of HEAD plus uncommitted and untracked changes, ignored files left out), root and command, and the tree did not change during the run: `PASS (cached: same commit <sha>, <when>, log <path>)`. So the developer's PASS before the commit answers the flow, the reviewer and the validator once that content is committed. A FAIL is never reused; `--fresh` always runs. Tests: `tests/test-tw-gate.sh` (also under bash 3.2).
- **`scripts/tw-mutants <area> <ID> --tree <copy>`, installed into projects: the task's mutant catalog, in one runner start.** Mutants are kept in the repository as `docs/tasks/<ID>.mutants/`: one `<NN>-<slug>.mutant` file each — `guarantee:` (the Acceptance/DoD line it breaks, `-` for none), `file:`, `added_by:`, optional `test:` and `equivalent:`, and the exact replacement between `--- old` / `--- new` / `--- end` — plus `test-command`, the command that runs only the task's tests. tw-mutants refuses the working tree, checks every entry against the throwaway copy (old text exactly once), and runs a baseline and every mutant in one `scripts/tw-run <area>` start with the copy as the project root (for `runner: docker`, the copy is what the container mounts). One line per mutant (`killed`, `SURVIVED … breaks: <guarantee>`, `survived, follow-up`, `equivalent`), a report in `.teamwright/logs/mutants/`; exit 0 when no survivor breaks a guarantee, 1 when one does, 2 for a stale or broken entry, 3 for a red baseline. Tests: `tests/test-tw-mutants.sh` (with a fake docker that counts starts and checks the mount).

- **tw-gate and tw-mutants outlive Claude Code's 10-minute Bash limit.** In an autonomous run the gate was cut by the limit and started again; agents also killed the test container to restart, or polled the log in `until grep …; sleep` loops. Both scripts now start the real run detached — its own session and process group (`scripts/hooks/_job.sh`, Python's `start_new_session`, bash 3.2 and macOS included), output to the log, a job directory keyed like the cache under `.teamwright/logs/{gate,mutants}/jobs/` — and wait in the foreground up to `TW_WAIT_SECONDS` (default 540). Done in time: the normal result and exit code. Not yet: `RUNNING: gate <area> (pid N), started <when>, log <path> - run the same command again to keep waiting`, **exit 75**. The same command again attaches to that run instead of starting another; a result that finished while nobody waited is printed by the next same call; a run of the same area (or task) on other content is waited for first; `--fresh` attaches to a running run rather than starting a second; a run killed without a result (pid gone) is reported, cleaned up and started again; a killed caller leaves the run going; `scripts/tw-gate --stop <area>` ends one. Role files, AGENTS.md and the flow: never wrap them in sleep loops or background calls — on `RUNNING` call the same command again; other long test commands run once through `scripts/tw-run` with output to a file. Tests: fake slow gates and catalogs with tiny wait budgets (attach, uncollected FAIL, `--fresh`, killed run, other content, killed caller, `--stop`).
- **`scripts/tw-gate --for-task <ID>` / `--for-diff <base>` and `--top`: gate the areas a task changed.** In one project the validator ran the server suite for a CI-only change. The task's changed files (its own commits — on a branch, those since it left the default branch; everywhere, commits whose subject names the id first, so a commit that only mentions the task in its body does not count — plus uncommitted and untracked) map to the areas whose `source_dirs`, `test_dirs` or `workdir` hold them; a file outside every area means the top-level gate (`--top`, every area when there is none), except records, docs and Markdown, CI configuration and tool settings, which need no local gate (`$TEAMWRIGHT_NO_GATE_RE`). The flow's Gate step, the code-reviewer and the task-validator run exactly the listed gates.
- **Throwaway copies get generated code and a warm build cache.** In one project every clean copy for mutants ran `build_runner` for ~5 minutes. New area keys: `generated: [paths]` (the outputs of `generate_command`) and optional `generate_inputs: [paths]` — tw-mutants copies the outputs from the working tree when the copy's inputs are unchanged, and otherwise runs `generate_command` in the copy inside the same runner start (exit 4 when it fails); `copy_env: {VAR: value}` — applied by `scripts/tw-run` under `TW_RUN_COPY=1`, `{cache}` = `.teamwright/cache/<area>/copy` of the main checkout (`/tw-copy-cache` in docker), e.g. `CARGO_TARGET_DIR: "{cache}/target"`, so a copy neither builds from cold nor tramples the working tree's target dir; `TW_CACHE_ROOT` makes a copy's docker runs reuse the main checkout's package caches. `scripts/tw-mutants <area> --tree <copy> --prepare` does only this step for tests run by hand. The installer validates the keys. Tests in `test-tw-mutants.sh` and `test-installer.sh`.
- **`scripts/tw-test <area> [tests ...]` and the test guard: tests only through the wrapper.** In one project's autonomous run the test-writer, after fixing one test, ran the same ~4-minute suite four times in a row: twice with the output cut by `| grep … | tail -15` (the failures were lost), once with `-p no:logging`, which removed the `caplog` fixture and produced 25 false errors, once right — ~12 minutes, and with one worker instead of the configured `PYTEST_WORKERS`; the developer ran the gate script directly twice. The role files already said "never cut output"; agents ignored it, so the tooling enforces it. `scripts/tw-test` runs the area's new `test_select_command` (`{tests}` = the selectors, shell-quoted; workers stay in the config string, e.g. `pytest -q -n ${PYTEST_WORKERS:-4} {tests}`), else `test_command` with the selectors appended, through `scripts/tw-run`; the whole output goes to `.teamwright/logs/test/`, the screen gets PASS/FAIL, exit code, duration, the counts (pytest, cargo test, go test, flutter/dart test, jest, vitest), the failed tests with their first error line (at most 30) or the last 15 lines, and the log path. A repeat on the same area files (tw-gate's area-scoped key), command and selectors answers from the cache — a FAIL too: the answer to a failure is its log; `--fresh` reruns. Detached like tw-gate (`RUNNING`, exit 75, the same call attaches); `--tree <copy>` runs in a throwaway copy. The new PreToolUse hook `scripts/hooks/test-guard.sh` (Bash) refuses test runners and gates called directly — built-in patterns (`pytest`, `python -m pytest`, `make test|check`, `flutter|dart|go|cargo test`, `npm|pnpm|yarn test`, `vitest`, `jest`, `phpunit`, `gradlew test`, `mvn test`, …, also behind `uv run`/`npx`, `sh -c`, `docker run` and inside `scripts/tw-run`), every area's `gate_command`/`test_command`/`test_select_command` and the top-level `gate_command` (e.g. a project's `tool/gate.sh`), and the new top-level `test_runner_patterns` — and test or gate output piped into `grep`/`tail`/`head`/`sed`/`awk`, wrappers included; the message names the command to run instead (`scripts/tw-test server tests/pipeline`, `scripts/tw-gate server`) and says to read the log. It has its own switch, because gate-first only warns: `process.test_guard: block | warn | off` (default `block`, also in gate-first), `TW_TEST_GUARD` in the environment Claude Code starts with wins; the area's lint, codegen, API and UI test commands through `scripts/tw-run` stay allowed. The installer validates the new keys. Roles: developer, test-writer, code-reviewer and task-validator, `AGENTS.md`, `gates.md` (new section *Test guard*), `tools.md`, `plugin.md`, the settings, adopt and init skills and the README carry one rule — tests only via `tw-test`, gates via `tw-gate`, mutations via `tw-mutants`; the test-writer's wrong implementations and the validator's hand-run tests in a copy use `tw-test --tree`. Tests: `tests/test-tw-test.sh`, `tests/test-test-guard.sh`, `tests/test-installer.sh`. A config command whose head is a script that only wraps another one (`tool/gate.sh sh -c '…'`) is not itself a signature — its inner command is checked, so lint, formatting and migrations through the same wrapper still run.
- **pre-push warns about a CI-skip marker on the pushed tip** (`[skip ci]`, `[ci skip]`, `[no ci]`, `[skip actions]`, `***NO_CI***`, `skip-checks: true`): CI decides by the tip's message, so the code under it and a pull request opened from it go unchecked — one project lost ~8 minutes on it. A warning, not a refusal. AGENTS.md, the flow's push step and `docs/usage.md` now say: never `[skip ci]` in a commit message, least of all on the last commit before a push; record-only pushes are skipped by the CI configuration (`paths-ignore`, `scripts/tw-ci-changes`).

### Changed
- **`process.batch.parallel` up to 10** (was 1–4): an owner running more parallel worktree sessions (and per-worktree tool slots, e.g. Serena) on one project hit the cap. Default stays 1 (off).
- **Roles run the gate through tw-gate.** The developer runs only the task's tests and the touched modules while working (`{{TEST_COMMAND}} <files>`, now in its parameters), and the full gate once before handing over, never cutting its output; the flow's Gate step, the code-reviewer and the task-validator run `scripts/tw-gate <area>` and accept a cached PASS on the same commit, still comparing `git status` before and after; their judgement stays independent. `AGENTS.md`, the role files, the flow, parallel and init skills, `gates.md` (new section *Gate runs*), `lifecycle.md`, `sessions.md`, `tools.md`, `plugin.md`, `usage.md`, `design-decisions.md` and the README describe it. Projects pick it up after `/plugin update` and `tw-install.py apply`.
- **A long gate is never run in the background.** The developer gives it a long timeout instead: in a run without an owner the session ends with the turn, and a background gate dies with it (the same autonomous run: a background role ended the session at `ANALYSIS`).
- **Mutation checks: mutants on the diff are review evidence, not a gate on every line** (generalized from a project's decision after one task failed acceptance four times, each on a new gap in one CI step, and one sweep ran ~109 mutants × 40 s). Following Google's practice — mutants on changed lines shown in code review as hints (Petrović, Ivanković, "State of Mutation Testing at Google", ICSE-SEIP 2018; Petrović, Ivanković, Fraser, Just, "Practical Mutation Testing at Scale: A view from Google", IEEE TSE 2021, arXiv 2102.11378) — the default for every project is now: (1) acceptance FAILs only on a survivor that breaks a stated Acceptance/DoD guarantee, named by the mutant; other survivors are follow-ups (the flow files them in the sprint's follow-up task); (2) a `sample` round adds 15–30 mutants aimed at the guarantees and the changed lines (was 3–6), a `sweep` — and the test-writer's `checker: true` sweep, now in its second spawn — covers the task's changed lines, not the whole seam; a whole-seam sweep only for a task marked `critical: true` (new task-template field: sync, recovery, data deletion); (3) the catalog `docs/tasks/<ID>.mutants/` is re-run first every round and only added to; (4) after two sweep rounds with `FAIL` the next verdict is `NEEDS_OWNER`, not a third sweep — the **verify gate now refuses anything else** (counted since the last `PASS` or `NEEDS_OWNER`; tests in `tests/test-verify-gate.sh`), and the router says so (`tests/test-tw-next.sh`); (5) machine mutation tools (mutmut, PIT, Stryker) belong in an optional nightly CI job, off the acceptance path. test-writer, task-validator and code-reviewer role files, the task and validation templates, `PRINCIPLES.md` P-005, `AGENTS.md`, the flow skill, `gates.md` (new section *Mutation checks*), `lifecycle.md`, `roles.md`, `sessions.md`, `tools.md`, `plugin.md` and the README describe it.
- **Throwaway copies use `mktemp -d`, never a hardcoded `/tmp`.** The test-writer's and the validator's copy snippets say why: when an area's tests run in containers started by the host's Docker (`runner: docker`, or a project wrapper), the copy must be on a path the host can mount, and `mktemp -d` honours `$TMPDIR`; a `/tmp` inside the agent's container is invisible to the host (an autonomous run lost ~6 minutes on a test container that got an empty directory from `mktemp -d /tmp/...`).
- **The gate cache keys on the area's files, not the whole tree.** In one project a task's gate ran 5 times, 3 of them after docs-only changes that invalidated the cache (10–14 minutes each). The key is now the working tree restricted to the area's scope: `source_dirs`, `test_dirs`, `workdir`, the dependency manifests and lockfiles at the root and the workdir, `.teamwright/config.yml`, the gate scripts and every repository file the area's commands name; a commit outside it answers `PASS (cached: <area> files unchanged since the run at commit <sha>, …)`. An area without `source_dirs`/`test_dirs`, an area running the top-level gate, and `--top` keep the whole-tree key. Records gain `key`, `key_after` and `scope`.
- **test-writer rules from the field.** (a) Every failure branch gets a mandatory "swallowed error / skipped failure path" mutant in the catalog — in one project a swallowed `?` was caught only by the validator, after deploy; (b) wrong implementations are minimal sketches of the one wrong behaviour, never a full or reference implementation — the same project's test-writer wrote 23 of them for one task, work the developer then redid; (c) before handing over it runs the area's `lint_command` and formatter on the files it wrote. Its copy snippets keep the copy when tw-mutants answers 75.
- **test-writer: one toolchain start for all mutants.** The bite check, the `checker: true` sweep and the failure-branch mutations run as one loop — apply a mutant, run only the task's tests, revert — in one `scripts/tw-run <area>` call, never the full suite per mutant. On a docker area each start loads the image and its models; per-mutant starts were most of a 22-minute first spawn.


### Fixed
- **`scripts/hooks/_job.sh` is committed executable.** It shipped as 644 while `install-hooks.sh` makes `scripts/hooks/*.sh` executable, so every project's working tree showed a mode change that agents could commit. The kit now commits it as 755, so the installer (which copies the kit's mode) and `install-hooks.sh` agree; `tests/test-installer.sh` checks that no shipped script is committed without its executable bit.

## [0.10.0] - 2026-10-23

### Added
- **The router and the progress report read tasks from per-task worktrees** (#12). Before, `tw-next` knew only `/teamwright:parallel`'s `tw/<ID>` branches, and read even those from the branch; a task worked in a hand-made worktree on its own branch kept its main-tree record, so the main checkout showed it `TODO`, offered to `start` it again or `resume` a task already merged there, and `tw-progress` listed it as an unassigned area because its analysis existed only on the branch. Now a worktree whose branch names a task — `tw/<ID>` or `task/<ID>`, any suffix after a separator (`task/T-12-parser`), or `$TEAMWRIGHT_TASK_BRANCH_RE` with the id in group 1 — supplies that task's state from its own copy of the record (status, analysis, review, verify and validation rounds), marked `in_worktree` and `branch`. The main tree skips it, offers `merge` (naming the branch and path) once it is `CODE_COMPLETE` or later, the human output lists `in worktrees:`, and `parallel.worktrees` in the JSON gives path, branch and status. A session in such a worktree sees only its own task. Tests: `tests/test-tw-worktrees.sh`.

## [0.9.0] - 2026-10-23

### Changed
- **The test-writer breaks each Acceptance failure branch before review** (#11). Its first spawn runs before the implementation exists, so the end-to-end test of a failure branch was first mutated by the validator after deploy; in one project `toothless-test` was the most frequent blocking finding (14 of 59) and 4 of 5 `VERIFY_FAIL`s were test gaps, each costing a merge, a deploy, a re-analysis and another review. Now `/teamwright:flow` spawns the test-writer a second time with `mode: failure-branch bite` once the developer's tests are green, before the gate: one mutation per failure branch on a throwaway copy that carries the uncommitted implementation, the test that guards it run there (for `surface: api | both` the end-to-end test verification will run; for a UI test, the state its wait reaches only after the branch ran), a surviving mutation means the test is rewritten. The result is a `### Failure branches` table under `## Tests`; the code-reviewer reads it (a missing row or a survivor is `toothless-test`) and does not re-run it, the task-validator re-runs it with its own mutations. Role files (test-writer, code-reviewer, task-validator), the task template, the flow skill (step 4 and resume), `lifecycle.md`, `roles.md`, `gates.md` and the README describe it. Projects pick it up after `/plugin update`: `/teamwright:status` reports the changed files, and `tw-install.py apply` (or `/teamwright:adopt` again) updates the ones the project did not edit.

## [0.8.6] - 2026-10-22

### Fixed
- **`tw-process` counted no ratified tails on macOS.** It finds the commits that set `tail_code: ratified` with `git log -G`, and the pattern used `\s`, a GNU extension that git on macOS (POSIX regex) does not know; the count was always 0 there. The pattern is `[[:space:]]*` now. Found by the macOS CI job once the bash 3.2 failures were out of the way.

## [0.8.5] - 2026-10-22

### Fixed
- **pre-push refused every push on bash 3.2 (the macOS default).** With no remote-tracking branches yet — a first push, or a new remote — the hook expanded an empty array under `set -u`, which bash before 4.4 treats as an unbound variable: `delivered[@]: unbound variable`, and the push was refused. The empty case now expands to nothing, as elsewhere in the hooks. The bash 3.2 CI job, which runs the existing pre-push tests in a `bash:3.2` container, was failing on this.
- **The demo died on macOS** (`from→: unbound variable`): bash 3.2 takes the bytes of a non-ASCII character after `$name` as part of the name. `examples/demo.sh` writes `${from}→${to}`, and `make lint` now fails on `$name` before a non-ASCII character in any shell file (`scripts/check-sh-names.py`) — Linux CI could not see it otherwise.
- Tests: `ls | grep` counts replaced with `find` (shellcheck SC2010); `test-tw-ci-changes.sh` imports `importlib.machinery` explicitly, which newer Python no longer pulls in through `importlib.util`.

## [0.8.4] - 2026-10-22

### Fixed
- **pre-push took record templates for tasks.** A code commit whose message names no known task is attributed to the task whose record it changes; any `docs/tasks/<name>.md` counted, so a commit that edited `_review-template.md` next to code was refused as `_review-template=<none>`, and the push needed `TEAMWRIGHT_ALLOW_PUSH=1`. Only a file named by a task id (`TEAMWRIGHT_TASK_ID_RE`) owns a commit now, as in `commit-msg`.

## [0.8.3] - 2026-10-14

### Added
- **`process.ready.after: verified | code_complete`.** With `code_complete` the router counts a `depends_on` as finished already at `CODE_COMPLETE` or `DEPLOYED`, so the next task starts while the dependency's pipeline, deploy and verification run, instead of waiting for `VERIFIED`/`DONE`. The default `verified` keeps the old rule. Validated as part of the closed `process:` list; reported in the router's `settings`; tests in `test-tw-next.sh`.

## [0.8.2] - 2026-10-09

### Fixed
- **A decision naming a task made its acceptance stale.** The router and the verify gate treat a commit that names the task and touches anything outside `docs/tasks/` as a code change. A `docs(decisions): #34 T-002 waits for the owner's check` commit therefore made the task's `NEEDS_OWNER` verdict stale: `/teamwright:blockers` stopped listing the owner's check, and `/teamwright:flow` asked for another acceptance round on unchanged code, which would end in `NEEDS_OWNER` again. A `PASS` followed by such a commit was refused at `DONE` the same way. Process records — `docs/tasks/`, `docs/sprints/`, `docs/process-reviews/`, `docs/decisions.md`, `docs/open-questions.md` — no longer count as code; one set, shared by the hooks (`_task.RECORD_RE`), the router and `tw-ci-changes`, with a test that keeps them equal.
- `/teamwright:blockers` classed a `NEEDS_OWNER` acceptance by every word of the validation record, so "deploys: false" made an owner's check of a source "infrastructure". The class now comes from the lines that say what the owner must do.

## [0.8.1] - 2026-10-09

### Fixed
- **Findings tables outside `## Findings` were invisible.** The review gate and `tw-process.py` read only the table under a level-2 `## Findings` heading, while reviewers often put it under `#### Findings` or straight under `### Review round N`. Such a record had no findings for the gate: with `process.review.blocking` set, an honest `REQUEST_CHANGES` was refused as "without a blocking finding", and an `APPROVE` with blocking rows passed. `tw-process` counted those rounds as send-backs without a blocking finding and left their findings out of the severity and category counts. The table is now the first one with a Severity column under a heading that starts with "Findings" at any level, or the first such table in the record when no heading says so; a round-2 status table without a Severity column is not taken for it.

## [0.8.0] - 2026-10-09

The rest of the first project feedback except the Spec Kit adapter (#1, designed separately): measuring a settings change, settings that did not reach a locally edited role, and acceptance rounds that never end.

### Added
- `tw-process.py --since <date>` and `--split-date <date>` (#9): review facts — verdicts, rounds, findings by severity and category, returned-by-category — keyed by the date each review record was committed; `split` reports them before and after. New `send_backs_without_blocking`: `REQUEST_CHANGES` rounds with no finding at or above the threshold in force, with their ids. `/teamwright:improve` uses both after a settings change.
- **Render drift** (#6): `tw-process.py` reports `render_drift` — a rendered file (AGENTS.md, a role file) whose settings line still carries another value than `process:` (a locally edited file the installer keeps as `kept-local`); only the settings fragment is compared, so local edits elsewhere do not count. The router lists it under `warnings`, and `/teamwright:settings` checks it after `apply` and offers to fix the line.
- Validation `method: sample | sweep` (#5). After two `FAIL` rounds in a row the verify gate accepts only `method: sweep` — every condition, guard, return and write of the changed code mutated, each killed, survived or equivalent — or `NEEDS_OWNER`; the router's `verify` reason says so. The validator re-runs the test-writer's wrong implementations and every earlier round's mutations before its own, so the list only grows. Task field `checker: true` (a seam whose guarantee is rejecting bad input): the test-writer's bite check is a sweep before the first review.

### Changed
- The review gate's verdict-versus-threshold check (#6) already blocks in `enforce`; in `gate-first` it warns, as every gate does — the drift warning is what catches a role working from an old threshold there.

## [0.7.2] - 2026-10-09

Fixes from the first feedback sent by projects running the plugin (issues #2, #3, #4, #7, #8), and a command for what waits on the owner.

### Added
- **`/teamwright:blockers`** (`scripts/tw-blockers.py`, read-only): everything waiting for a person — open questions with the tasks they hold, escalated reviews, `NEEDS_OWNER` acceptance, `BLOCKED` and held tasks, stale `blocked_on`, uncommitted or unpushed work — classed (credentials, infrastructure, external, device, decision) and ordered by the open tasks each unblocks, dependents included. Then, on the owner's request, one question at a time with context and options; each answer is recorded as a decision row, the question's status, cleared `blocked_on` and `BLOCKED → TODO`, in one commit after "yes".
- **`scripts/tw-ci-changes`**, installed into projects (#8): tells CI whether the push since the previous run of the ref carried code or only task records, so the gate job of a pull request is skipped on bookkeeping pushes. Usage, the job snippet and why not `[skip ci]`: `docs/usage.md` (CI: record-only pushes); init, adopt and improve point to it.

### Fixed
- Analysis gate (#2): the shell check looked at the whole command string, so `grep`, `cat`, `mkdir`, `git status` or a heredoc that only named a task record next to the word `status` were denied (14 of 37 denials in one project). It now denies only when the write target of `sed -i`, `perl -i`, a `>` redirect or a `tee` without `-a` is a task record — also after `cd docs/tasks`, which the old check missed.
- pre-push DRAIN (#4): a commit touching only `PRINCIPLES.md`, `AGENTS.md`, `CLAUDE.md` and `docs/**` — the process-review commit `/teamwright:improve` prescribes — is bookkeeping and no longer refused when it names a `TODO` task.
- Journal from a git worktree (#7): `tw-context.py` and `teamwright-metrics` read the main checkout's `.teamwright/logs` when the worktree has none (the hooks write there); `teamwright-metrics` also honours `TEAMWRIGHT_LOG_DIR`.
- Session outcome while a role runs in the background (#3): a `Stop` whose final message ends on the flow's `waiting for <role> on <ID>` line is journaled as `waiting` (`outcome_source: waiting-line`), even when the spawn is not journaled as returned. `teamwright-metrics` counts sessions whose last `Stop` is `waiting` as `sessions_ended_waiting`, no longer as `sessions_without_outcome`.

## [0.7.1] - 2026-10-05

Documentation caught up with 0.5–0.7.

### Changed
- `docs/process/gates.md`: the review gate's threshold check (item 6), shell appends allowed by the analysis gate, new files skipped by the patch guard, DRAIN for docs/specs-only commits and `wip/*` branches, `TEAMWRIGHT_DOC_PATHS_RE` and `TEAMWRIGHT_WIP_REFS_RE`, parallel sessions in worktrees.
- `docs/process/lifecycle.md`: what returns a task from review under a threshold; follow-ups.
- `docs/process/plugin.md`: router actions `merge` and `stop`, worktree sessions, `settings` and `parallel` in the output.
- README: 11 commands, process settings, parallel worktrees, `tw-req`, the test-writer's bite check, CI-only tests, the validator's worktree, glossary (process settings, pass, follow-up), `scripts/tw-req` in what gets installed; `docs/README.md` index.

## [0.7.0] - 2026-10-05

The rest of the first pilot's feedback, except a container-side language server wrapper and a size budget for the analysis block.

### Added
- **Parallel tasks** — `process.batch.parallel` (1–4, default 1 = off) and `/teamwright:parallel`: ready tasks are analysed in the main tree, those whose `analysis.seam` paths do not overlap are grouped (a seam that names no path runs alone), and each gets a worktree on `tw/<ID>` and its own session (`/teamwright:flow <ID>`). Approved branches are rebased, gated in their worktree and fast-forwarded in one at a time; their journals are appended to the main one (`scripts/tw-parallel.py`: `plan`, `start`, `status`, `logs`). Router: the main tree skips tasks running in worktrees and offers `merge` when one is approved on its branch; a worktree session sees only its own task and ends at `CODE_COMPLETE` (no push, no verification there).
- **Tests that run only in CI** — `areas[].ci_workflow`. pre-push treats a push to `wip/*` (`TEAMWRIGHT_WIP_REFS_RE`) as CI only, not a delivery: DRAIN does not apply, no status changes, the pause still does, and commits on remote wip branches never count as delivered for a later push. The flow confirms red and green with a run on `wip/<ID>` before review; init and adopt add the `wip/**` trigger.
- **`scripts/tw-req <ID>`**, installed into projects: a requirement's row in `docs/requirements.md`, every spec or doc section that names it, the tasks that cite it, its open-question row. Roles use it instead of reading documents whole; they point at code by symbol, not `file:line`.
- Serena adapter: index `markdown` too (Marksman), read one section of a document by its heading; `tw-context.py` notes when documents are not indexed.
- **Bite check by the test-writer** — before the developer starts, 2–3 deliberately wrong implementations in a throwaway worktree, each caught by a test, recorded under `## Tests` in the task (new template section); the reviewer reads it.

## [0.6.0] - 2026-10-05

The pipeline stays fixed; its steps get parameters the owner sets per project, and the process gets a way to measure and improve itself. From the first long pilot: 46 % of review rounds were send-backs, 127 of 192 findings were Low; the context tool was configured but did not index the main language, and nothing said so.

### Added
- **Process settings** — `process:` in `.teamwright/config.yml`, a closed list: `review.blocking` (`low` | `medium` | `high`), `batch.max_tasks` and `batch.by_priority` (tasks per flow pass, capped per priority), `autonomy.start` (`ask` | `auto`) and `autonomy.continue`. Missing keys keep the earlier behaviour. The installer validates them and renders them into `AGENTS.md` and `code-reviewer.md` (`{{REVIEW_BLOCKING}}` …).
- Review gate: with `review.blocking` set, `APPROVE` with a blocking finding and `REQUEST_CHANGES` without one are refused; the record's findings table gains a Category column. Critical and `secret-leak`, `security`, `weakened-test`, `done-not-working`, `recurrence` block at any threshold. Findings below it are collected by the flow into one `review-follow-up` task per sprint.
- Router: `tw-next.py --pass <ids>` applies the pass cap (`budget`, new action `stop`); `autonomy.start: auto` clears `ask_owner` on `start`; output carries `settings`.
- `/teamwright:flow`: with `autonomy.continue: true` the pass goes on after a barrier and asks push once, at the end of the pass.
- `/teamwright:settings` — show and change the settings through `config.next.yml` + `apply`, with the data behind each choice; adopt and init ask once.
- `/teamwright:status` shows the settings and checks the context tool: languages indexed against each area's languages (`.serena/project.yml`), and the share of code reading through the tool per role from the journal (`scripts/tw-context.py`).
- `/teamwright:improve` — process review from git, records and journals (`scripts/tw-process.py`: findings by severity and category under the threshold in force, verdicts, settings history, `tail_code: ratified`, bookkeeping share, record sizes, open follow-ups; `teamwright-metrics --split-date` at the last settings change); proposals routed to a setting, a project rule, a task, or feedback; report in `docs/process-reviews/<date>.md`.
- `/teamwright:feedback` — an issue through the repository's forms (`gh`, or a pre-filled link) or a pull request from a fork, anonymised, after the owner reads it; duplicates checked first.
- `/teamwright:progress` reports open follow-ups.

### Changed
- `docs/process/sessions.md` §3 "Batching" is now "Passes": the cap comes from the settings and is checked by the router; P1 tasks may share a pass when the owner allows it. Tasks of a pass still run one after another in one working tree.

## [0.5.1] - 2026-10-05

From the first long pilot (4 days, 585 commits, 70 reviews, 33 tasks closed): fixes for false positives and one disk-filling instruction.

### Fixed
- pre-push (DRAIN): a commit that touches only `docs/**`, `specs/**` or `openspec/**` ships no code and belongs to no task (before, only `docs/tasks/**` did): recording a decision or a spec that names a TODO task no longer needs `tail_code: ratified`. `TEAMWRIGHT_DOC_PATHS_RE` overrides the pattern.
- Analysis gate: appending to a task file through the shell (`>>`, `tee -a`) is allowed — an appended note lands after the front matter and cannot change the status. Overwriting (`>`, `tee`, `sed -i`) is still denied.
- patch-guard: a file the commit creates is not inspected; a list in a new file is its content, not "one more case".
- task-validator: mutations run in a `git worktree` of the committed revision, inside one script whose `trap` removes it (`git worktree remove --force`, then `rmdir`), never in a `cp -a` copy that dragged build output and caches along (one filled a disk at 2.4 GB) and that the agent could not delete (`rm -rf` is denied). Uncommitted task changes → the validator stops and reports.
- `/teamwright:flow`: a role the runtime started in the background is waited for with one blocking wait; with none available the turn ends with a "waiting for" line (journaled `waiting`) and the completion notification resumes it — no polling loops or `sleep`.

### Changed
- init and adopt propose `paths-ignore: ["docs/tasks/**"]` on the CI `push` trigger: task bookkeeping no longer runs the full CI.

## [0.5.0] - 2026-10-05

A progress report for the owner. Projects already kept their own progress commands, each tied to how that repository stores tasks; the generic report counts teamwright's records, and an adaptation step fits it to the rest.

### Added
- `/teamwright:progress` and `scripts/tw-progress.py` (read-only): tasks done by status, sprint (goal, pending forks), plan stage (by FR-NN; FRs without tasks listed) and area (by the directory `analysis.seam` names, longest first; unmatched tasks listed, never guessed), in percent; in-flight work, the router's next action and ready queue, owner decisions, open questions, risks (VERIFY_FAIL, open rca, recurrences, two or more review rounds), git state. `--gate` runs every configured command.
- Per-project adaptation: `.teamwright/progress.json` (per-task `areas`, `area_rules`, a `milestone` of plan stages, an `extra_command` for work kept outside task records) and `.teamwright/progress.md` (what the project adds to the report). `/teamwright:progress --adapt` writes them from what the repository has — an earlier progress command, a spec tool's task lists; adopt (inventory and step 15) and init (sprint 1) run the same step.

## [0.4.5] - 2026-10-03

From the first live init: the project was cloned on a second machine and `/teamwright:flow` did not exist there — the plugin and `core.hooksPath` live on the machine, not in the repository, and nothing said so.

### Added
- Install enables the plugin in `.claude/settings.json` (`enabledPlugins`) and names its marketplace (`extraKnownMarketplaces`), so Claude Code offers both when a fresh clone is trusted. The source is the GitHub/git/URL source Claude Code already knows, or the `origin` of a local checkout with its non-default branch; a remote with credentials is never written; existing entries are kept.
- `.teamwright/installed.json` records the installing plugin and version under `@kit` (plan action `kit-version`).
- `scripts/hooks/session-check.sh` (SessionStart, never blocks): reports a missing plugin, a plugin older or newer than `@kit`, and git hooks that are off, with the commands that fix each. `TEAMWRIGHT_SESSION_CHECK=0` turns it off.
- `docs/usage.md`: "Another machine or a fresh clone"; init and adopt reports say how a clone gets the plugin.

### Changed
- Tests run with their own `CLAUDE_CONFIG_DIR`, never the developer's plugin registry.

## [0.4.4] - 2026-10-02

Documentation: `/teamwright:init` is described as fully as `/teamwright:adopt` — the README quickstart and first day for both paths, the nine init steps in `docs/usage.md`, the glossary (requirements document, walking skeleton, validation record), two design decisions (requirements before the stack; acceptance as a record), the `kept-project` install action in `plugin.md`.

From a third pair of dry runs on 0.4.3: the roast economy worked — 47 owner questions in 18 exchanges without a brief (was 77 in 27) and 29 in 15 with one (was 61 in 21), two roast rounds each. The remaining friction:

### Fixed
- Round rules: the two-round cap overrides "another round after an accepted `Changes build: yes`"; after round 2 the owner's answer closes each remaining High, with a header that says so. A round is skipped when every `NOT_READY` cause was accepted verbatim with tag `no`. The reviewer knows the cap. An orphan record from an interrupted reviewer is removed and the round rerun.
- Section 9 has a **UI verification** row (template and reviewer table): a runner teamwright has an adapter for, or `none` with the reason. A runner without an adapter (a headless browser on the host) becomes `none` + `ui_verify_deferred` and a test task. `check-commands` notes a deferral whatever `ui_verify` is, and the `none` adapter no longer demands a runner task when the owner deferred UI verification.
- A check the install policy forbids is a decision, not a sprint-1 task nobody may finish; init does not re-ask what section 6 answered.
- `open-questions.md`: the status comment moved above the table, so new rows append cleanly.

### Changed
- Fewer exchanges: one commit consent per run; the section 9 block, the Highs and the Medium/Low batch of a round in one exchange; an interview proposal table confirmed as one question; tools proposed as one block that respects the install policy, single-provider capabilities stated; setup consents (scaffold, apply, enforce) as one block; all specs reviewed at once. No "copy to docs/sources?" for a text source already in the repository.
- init fills placeholders before the first `apply`, and commits the skeleton before `check-commands` so its "modifies tracked files" check sees something. The reviewer proposes one area per process or toolchain.

## [0.4.3] - 2026-10-02

From a second pair of dry runs on 0.4.2: nine of ten earlier init problems were gone, but the owner was asked more, not less (61 and 77 questions) — every Medium and Low finding was a separate decision, and accepted changes after `READY` triggered extra rounds.

### Changed
- Roast economy: Medium and Low findings go to the owner as one question ("accept all", "all except …", "go through them"). The reviewer tags each finding `Changes build: yes | no`; another round runs only after `NOT_READY` or an accepted `yes` finding, and checks the changed rows. At most two rounds without a Blocker. The header's `Roast:` names the version it was run on.
- The interview asks what may be installed on the dev machine, in CI and on the server; the reviewer gets that policy and the host's toolchain and proposes only a stack that can run here. It no longer decides task classification (`surface`).
- init: `ui_verify` follows section 9 when it decided UI verification; a tools choice that contradicts section 9 goes back to the owner. CI pins the deploy target's version. The gate is run once for the report. Chores state their own failure branch. `config.next.yml` keeps `mode: enforce` after enforce.

### Added
- `ui_verify_deferred: "<decision>"`: the owner's recorded decision to go without UI verification for now. `check-commands` notes the missing `e2e_ui_command` instead of failing, and UI tasks carry a `verify_exception` instead of depending on a runner task that cannot happen.

### Fixed
- `npx` refusing to download a missing package (`npx canceled due to missing packages`) is not runnable (environment), not a test failure. The Playwright adapter runs `npx --no playwright test` and asks before installing browsers.
- Patch guard no longer warns about files the installer wrote (`.teamwright/installed.json`) on the install commit.
- The requirements skill skips the "which document is the base" question when nothing was found, removes the templates' example rows, and accepts any source locator.

## [0.4.2] - 2026-10-02

Fixes from two dry runs: `/teamwright:init` on an empty repository and `/teamwright:requirements` on a short brief in another language. Both reached the end; these are the places where the agent had to guess.

### Fixed
- Requirements before install: the skill creates `docs/requirements.md`, `docs/open-questions.md` and `docs/decisions.md` from the kit, spawns the reviewer as a general-purpose agent with the role file when the type is not installed, and points it to the kit's process docs; missing inputs are skipped, not findings.
- The first roast could never be `READY`: section 9 is empty by design until the roast, yet the reviewer counted it as High. The reviewer now always proposes section 9 in its own table from round 1; a proposal is a question, not a finding. The record has slots for proposed technical decisions and scope against time.
- After `READY`: Medium and Low are accepted, declined or left open; only changes that do not alter what gets built go in without another round. The header records the roast and the source; source pointers stay as the trace.
- Reviewer weighting: a contradiction one clause fixes is High, not Blocker; `no failure branch: <reason>` is accepted for requirements that cannot visibly fail; findings are weighed against the stated constraints, and a Low open for two rounds becomes an open question.
- "Spawn in the foreground" replaced by "spawn and wait for its record" (the runtime may run agents in the background). Interview rounds group gaps by topic; fewer than three questions is fine; technical decisions are confirmed as one block.
- `apply` no longer reports a conflict for project documents written before install (`docs/requirements.md`, `open-questions.md`, `plan.md`, `architecture.md`, `decisions.md`): they are `kept-project`.
- `check-commands` reports each command's runner and duration, and a configured `ui_verify` with no `e2e_ui_command` as not runnable — it no longer lets a project into `enforce` with a UI runner that cannot run.
- `verify-gate.sh` is executable in the kit, like the other gates.

### Added
- `no_mcp: [capability, ...]` in the config: the tool is used without its MCP server, which is not added to `.mcp.json`. init asks about each MCP server separately.
- A task line `non-blocking: OQ-NN — <why>` stops the router's "mentions unresolved OQ" warning.
- Requirements template: a `Source:` header line; priority and release columns for non-functional requirements, so traceability covers them.
- init: lists the providers per capability; a path for a tool the owner declines to install (a sprint-1 task); generator and codegen only if the stack has them; CI for host runners; the owner reviews `none` specs; `architecture.md` and `decisions.md` filled; unresolved placeholders proposed through `config.next.yml`; T-001 while the UI runner is blocked; wider `allowed-tools` for both skills.

## [0.4.1] - 2026-10-02

Fixes from a code review of 0.3.4 and 0.4.0.

### Fixed
- Acceptance verdicts are records now, not lines in `## Validation`: `docs/tasks/<ID>.validation/<n>.md` with `verdict`, `commit` and `validator`, written only by task-validator through the verify gate (append-only, next round only, no shell writes, ledgered), template `docs/tasks/_validation-template.md`. A verdict counts only for the task's current code — the freshness rule of verify records. Before, an old `PASS` closed a task whose code had changed since; deleting a later `FAIL` brought an earlier `PASS` back; and formatting variants of the verdict line were silently missed.
- Router loop after an acceptance `FAIL`: the old `FAIL` stayed the latest verdict, so after the fix the router kept sending the task back to `IN_PROGRESS`. A verdict older than the task's last code commit is now stale, and the router asks task-validator for a new round.
- Freshness without a code commit naming the task: a record whose commit is not `HEAD` still counts when everything changed since is under `docs/tasks/` (the records themselves were committed after the check).
- `/teamwright:init` could not run `/teamwright:requirements`: the skill disabled model invocation. It is now invocable by the model.
- Journal: a `Stop` is `waiting` only while an agent type the session launched has more spawns than finished subagents of that type — a nested or helper agent of another type no longer ends the wait. Task ids come from the spawn description, else from the prompt (0.3.4 kept only the first prompt id, which could drop the reviewed task and make the review gate refuse a real reviewer); the flow names only the task in the description. The `Stop` handler reads `tools.jsonl` once.
- `inventory` kind: a failing `git ls-files` falls back to walking the tree instead of reporting `empty`; files teamwright installed do not count, so an interrupted init is still a new project. Requirement documents are matched on whole words of the file name (`отзывы` is not `тз`, `inspection` is not `spec`), only top-level and `docs/` READMEs count, and named documents come first.

## [0.4.0] - 2026-10-02

`/teamwright:init` starts from the requirements, not from the stack.

### Added
- `/teamwright:requirements`: builds `docs/requirements.md` before any spec or task. The owner's brief, PRD or terms of reference is the base; without one, an interview section by section (Jobs To Be Done, story map with MoSCoW and no-gos, EARS requirements with a failing example each, ISO/IEC 25010 as a checklist with numbers, constraints, glossary, integrations, pre-mortem). Answers in the owner's language, the document in English.
- `requirements-reviewer` role: a fresh agent roasts each draft — every requirement against ISO/IEC/IEEE 29148 (necessary, unambiguous, verifiable, singular, feasible), failure branches for every Must, the views of user, developer, tester, store or legal reviewer and operator, a pre-mortem, scope against time — and proposes the technical decisions (stack, what "deployed" means, where verification runs) from the requirements. Record `docs/requirements.reviews/<n>.md`, verdict `READY` / `NOT_READY`; the loop repeats until ready, then the owner approves.
- `inventory` reports `kind` (`empty` / `docs-only` / `code`) and `requirement_docs`: init vs adopt is decided by the installer, not by the model's impression, and a docs-only repository's brief becomes the base of the requirements.

### Changed
- `docs/requirements.md` template: ten sections with the practice for each, technical decisions and assumptions with a status.
- `/teamwright:init`: requirements → tools → stack, walking skeleton (the app starts, one real test per area, the running system reports its commit), gate and CI running the same gate → install and `enforce` → specs and tasks derived from the approved requirements feature by feature (Spec Kit: specify, clarify, checklist, plan, tasks, analyze) with every release-1 Must covered by a task → sprint 1 with T-001 as the first end-to-end slice → offer `/teamwright:flow`. `check-commands` runs in the foreground with no parallel edits.
- `/teamwright:adopt` offers `/teamwright:requirements` when the requirements are still the template.

## [0.3.4] - 2026-10-01

Fixes from the first full task cycle on a pilot project (analysis → implementation → review with a send-back → approval → `DONE` in 22 minutes). The cycle worked; the finish and the journal did not.

### Fixed
- `DONE` without an acceptance check. A task with `deploys: false` and `surface: none` was closed straight from `CODE_COMPLETE`: the flow skill and the router said "nothing to verify, close", while `lifecycle.md` requires the task-validator's acceptance verdict `PASS`. The task reached `DONE` with an empty `## Validation` and unchecked Acceptance items. Now the router sends such a task to the task-validator for acceptance only, and the verify gate refuses `DONE` unless the latest verdict in `## Validation` is `PASS` — for every surface. Verdicts are written only by `task-validator` and are append-only (ledger `.teamwright/sessions/<ID>.validation.jsonl`); the template placeholder is not a verdict. `VERIFIED` tasks without a verdict also route to the validator.
- Review evidence counted for the wrong tasks. The journal took every task id in a spawn prompt, so a reviewer started for one task whose prompt named the owners of a red gate was recorded as a reviewer spawn for those tasks too (review gate, `approvals_with_reviewer_spawn`). `task_ids` now come from the spawn description, else the first id in the prompt.
- A successful session looked like a series of crashes. When the runtime runs a role in the background, every turn ends while the role works and was journaled as `outcome: none`. Such a `Stop` is now `outcome: waiting` (`outcome_source: open-agent`), and `sessions_without_outcome` counts each session's last `Stop`, not every `Stop` record.
- Runtime helper agents in the metrics. `SubagentStop` records with no agent type and no tool calls (the runtime's own helpers, every ~30 s during a role) are left out of subagent outcomes and counted separately.

### Added
- `gates.jsonl`: every gate warning and denial is journaled (gate, decision, session, agent, tool, first line of the reason). The metrics report gate warnings and denials, per gate in the breakdown — the data for deciding when to switch from `gate-first` to `enforce`, which the pilot did not have.

## [0.3.3] - 2026-10-01

Fixes from a documentation coverage audit and a practices review: the docs now say what the code does.

### Fixed
- Review gate: after two `REQUEST_CHANGES` rounds in a row, the third review record may only be `ESCALATE` or `REJECT_RECURRENCE`. It used to refuse only a third `REQUEST_CHANGES` and allowed `APPROVE`, contrary to `lifecycle.md`, the reviewer role and the README. Send-backs are counted per run: an `APPROVE` or `ESCALATE` ends it, so a task back from `VERIFY_FAIL` or an owner decision starts a new count.
- rca analysis contract: the gate requires `root_cause`, `evidence`, `decision` for a `type: rca` task, but `lifecycle.md`, the problem-investigator's output block and the task template described the five feature fields, so an rca task filled per instructions could not enter `IN_PROGRESS`. The template carries a commented rca block, the investigator shows both blocks, and a test fills every documented block as written and passes the gate. `developer.md` no longer says three fields suffice for a feature.
- Analysis gate exit text and `gates.md`: a root cause that cannot be proven yet goes to `BLOCKED` with `blocked_on`, as the lifecycle diagram says (was: stay `TODO`).

### Changed
- Tiers match the code: P-001 T1+T3 (analysis gate), P-003 T1+T3, P-004 T1 (no hook runs the gate), P-008 T0 (the journal records facts, nothing warns), P-009 T1+T3 with CI only if the project adds it, patch guard T2 everywhere. `gates.md` and the README state that Claude Code gate tiers apply in `enforce` mode.
- The undefined "validator module" is gone: the task-validator writes the verify record the verify gate checks, and the orchestrator acts on its acceptance verdict (`FAIL` → `IN_PROGRESS`, `NEEDS_OWNER` → owner).
- Lifecycle: sprints defined (active sprint, who opens and closes it; the sprint template no longer copies statuses); `class`, `implemented_by` (set by the orchestrator at `→ NEEDS_REVIEW`) and `review` in the field table; missing transitions on the diagram; how rca exits (b) and (c) reach `DONE`; `depends_on` is ready when `VERIFIED` or `DONE`, as the router computes.
- Installed projects stand alone: the `CLAUDE.md` template points to `AGENTS.md` and `docs/process/`; `AGENTS.md` and every role file point to `gates.md` for refusals and mention `TEAMWRIGHT_PAUSE`; installed docs use project paths and name `tw-install.py` / `tw-next.py` as plugin scripts.
- Consistency: test-writer runs after `ANALYSIS → IN_PROGRESS` and asks for characterization tests; `enforce` is run or approved by the owner, lowering is owner-only outside Claude Code; the `CLAUDE.md` budget is the hook's 40 KB; `gates.md` lists every environment variable the hooks read and explains patch-guard vs metrics areas; `decisions.md` has Task and Decided by columns; open-question status words match the router.
- README: a Practices section, links from "What gets installed" to the template files, adapter links in Tools, a Commands table, more Known limitations; `docs/README.md` indexes the documentation.
- `make lint` checks that relative links and anchors in all Markdown resolve (`scripts/check-links.py`).

## [0.3.2] - 2026-10-01

### Fixed
- `commit-msg`: no "preferred subject" note for a new task committed as `chore(task): T-001 →TODO` (no FROM status, as documented), or for templates in `docs/tasks/_*.md`.

### Added
- `examples/demo.sh` (`make demo`): an offline walkthrough that installs the kit into a throwaway repository and moves one task through the analysis, review and verify gates, printing each gate decision, then runs the metrics. `tests/test-demo.sh` runs it in `make test`.
- `docs/assets/demo.gif`, recorded from the demo with `examples/make-cast.py` and agg.
- `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`, issue and pull request templates.

### Changed
- README rewritten for a first read: what it is, quickstart, a short lifecycle diagram, real demo output instead of a sample from an empty repository, a first-day walkthrough and a glossary. Onboarding, gate modes, the flow router, runners, configuration, updating and manual install moved to `docs/usage.md`.
- `docs/process/plugin.md` is the installer and config reference only; how the kit is checked, released and extended, and the plugin facts it relies on, moved to `CONTRIBUTING.md`.

## [0.3.1] - 2026-10-01

### Fixed
- Hooks and `tw-run` work under bash 3.2 (the macOS default): embedded Python is read into a variable instead of a heredoc inside `$(...)`, which bash 3.2 misparsed. `make lint` rejects the old pattern.

### Changed
- CI: every job has a time limit; a Linux job runs the tests under bash 3.2 in a container.
- Author named in `LICENSE` and the plugin manifests; manifests link the repository.
- CI: the kit's own secret scan uses a root `.gitleaks.toml` that extends the shipped config and allowlists the synthetic secrets in `tests/`; `actions/checkout@v5`.
- Docs: install commands point to `smykov/teamwright`; maintainer guide (`CLAUDE.md`) in English; design rationale in `docs/design-decisions.md`; internal build plan removed.

## [0.3.0] - 2026-10-01

Fixes from re-adopting an existing project and running the first `/teamwright:flow` on it.

### Changed
- `/teamwright:flow`: role agents run in the foreground and the orchestrator never ends its turn while one is running; after every role result the record and status change are committed and the router is re-run; every turn ends with the end-of-session block, its `Outcome: barrier|idle|escalate|interrupted` line last, in plain text.
- `/teamwright:flow` checks at start that the configured context/docs MCP tools are connected and falls back to built-in search with a note when they are not.
- `/teamwright:adopt`: `check-commands` runs in the foreground with no edits meanwhile; the "Next steps" order and the offered task come from `tw-next.py`, never a separate ranking; Next steps names MCP servers that need a restart; blocking open questions go into `blocked_on`.
- `tw-next.py`: a ready task inherits the highest priority of the open tasks that depend on it (transitively), and the reason says so; ties are broken by how many open tasks it unblocks, then id (as `lifecycle.md` already specified).
- `tw-next.py`: a `TODO` with a non-empty `blocked_on` is not ready; `blocked_on: OQ-NN` holds until the question is `answered` or `dropped` in `docs/open-questions.md`. New `warnings`: a task that mentions an unresolved `OQ-NN` with an empty `blocked_on`, and a `blocked_on` naming only answered questions.
- `check-commands`: only tracked changes inside the area's `workdir` fail a command; changes elsewhere during the run are a note. Environment errors (service not reachable, Docker unavailable, missing binary, no device) are `not-runnable` with the reason instead of `fail` (heuristics in `docs/process/plugin.md`).

### Fixed
- `journal.sh`: when the runtime does not pass `last_assistant_message`, the outcome is read from the last assistant text in the transcript (`outcome_source` records where it came from); a `SubagentStop` without `agent_type` takes it from that agent's own tool-call lines.
- Plugin version: `plugin.json` said 0.1.0 while 0.2 was shipped, so `/plugin update` from a git marketplace reported "already at latest version".

### Added
- `CHANGELOG.md`, `make release-check` (bump rule vs the last `v*` tag), and a lint check that `plugin.json`, `marketplace.json` and the changelog agree on the version.

## [0.2.0] - 2026-10-01

Shipped with `plugin.json` still at 0.1.0.

### Added
- `scripts/tw-run` toolchain runner (host or Docker, by default the CI's image) and `tw-install.py check-commands`.
- `/teamwright:flow` with the deterministic router `scripts/tw-next.py`.
- `/teamwright:adopt`: product goal, toolchain step, commands checked after apply, `ui_verify` rule, Next steps.
- Config changes at any time through `.teamwright/config.next.yml` and `apply --config`; `apply --accept` for hand-merged files.
- Secret scan finding classes; inventory reads versions from manifests and reports unfilled docs.

### Changed
- State guard blocks only real writes to teamwright's own state.

## [0.1.0] - 2026-10-01

### Added
- First plugin release: `/teamwright:adopt`, `/teamwright:init`, `/teamwright:reconfigure`, `/teamwright:status`; installer `tw-install.py`; provider adapters; gates as Claude Code hooks and git hooks; role agents; metrics CLI.
