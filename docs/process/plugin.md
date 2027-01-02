# Plugin packaging and the installer

How teamwright ships as a Claude Code plugin, and what `scripts/tw-install.py` does. This page is the installer and config reference; it stays in the kit and is not copied into projects.

## Layout

The repository is both the marketplace and the plugin:

```
.claude-plugin/marketplace.json   marketplace "teamwright", one entry: plugin "teamwright", source "."
.claude-plugin/plugin.json        plugin manifest (name, version, description, author, license, keywords)
commands/ or skills/              /teamwright:adopt, :init, :requirements, :flow, :router, :analyze, :red-tests, :implement, :review, :verify, :parallel, :sprint, :groom, :reconfigure, :status, :progress, :blockers, :settings, :update, :improve, :metrics, :feedback (default scan locations)
scripts/tw-install.py             deterministic installer called by those commands
scripts/tw-next.py                read-only router for /teamwright:flow, :router and the stage commands (next action, stage, candidates; JSON or summary)
scripts/tw-progress.py            read-only progress report for /teamwright:progress (JSON or summary)
scripts/tw-dashboard.py           the owner's page of /teamwright:progress --html (numbers; tw-dashboard-page.py renders)
scripts/tw-blockers.py            read-only: what waits for a person, by class and by what it unblocks (blockers)
scripts/tw-github.py              read-only: the autonomous queue on GitHub, Issues, runs and pull requests (blockers, progress)
scripts/tw-context.py             read-only: does the context tool index the areas' languages, is it used (status)
scripts/tw-process.py             read-only: review findings, send-backs, settings history and render drift, DRAIN exceptions, record sizes; --since / --split-date (improve)
scripts/tw-parallel.py            parallel tasks: group by disjoint seams, worktrees on tw/<ID>, context index per worktree, headless stage runs, status, journal merge
scripts/tw-sprint.py              candidates for the autonomous queue (dependencies, seams, what could stop a chain, user-value group), their Issues and label
scripts/tw-groom.py               read-only: facts about the open backlog (what is left, possibly done, stale seams, settled blocks, plan stages with no task) and the check of grooming proposals (groom, sprint)
scripts/tw-doctor.py              read-only: what the project and its autonomous contour still need, one check per requirement (adopt, status, update, sprint)
providers/<capability>/<provider>.md   tool adapters (read by the installer, not copied wholesale)
template/                         files installed into a project
docs/process/                     process reference, copied into projects (except this page)
```

Install for a user:

```bash
claude plugin marketplace add smykov/teamwright     # or a local path to a checkout
claude plugin install teamwright@teamwright
```

The plugin registers **no hooks of its own** (no `hooks/hooks.json`, no `hooks` key). Gates are installed per project into `.claude/settings.json` and run from the project's `scripts/hooks/`, so a project works the same with or without the plugin installed.

How the kit itself is checked and released, and the Claude Code plugin facts this layout relies on: [CONTRIBUTING.md](../../CONTRIBUTING.md).

## tw-install.py

Python 3 stdlib only. Every subcommand takes `--project PATH` (default: current directory), `--dry-run` and `--json`; `--providers DIR` and `--kit DIR` point at another adapter directory or kit checkout (tests use both).

| Subcommand | Does | Writes |
|---|---|---|
| `inventory` | JSON: CLAUDE.md / AGENTS.md / PRINCIPLES.md (size, markers), `.claude/agents`, `commands`, `skills`, settings hook events, `.mcp.json` servers, spec tool dirs (`.specify`, `openspec/`), CI and build files (Gradle and Maven included, module build scripts too), test dirs (Gradle modules' `src/test`, `src/androidTest`, ...), `gradle` (modules, Android modules, suggested commands — candidates adopt checks with `check-commands`), lock files, secret-looking files (tracked, untracked or ignored), git state (`core.hooksPath`, dirty, legacy `.git/hooks`), teamwright config and mode, providers detected by their adapters' `detect`; `versions` — per manifest or lock file within 3 levels (`package.json` engines/dependencies/devDependencies/packageManager, `package-lock.json` resolved versions of direct dependencies, `pubspec.yaml` environment and dependencies, `pubspec.lock` direct packages and `sdks`, `go.mod`, `.nvmrc`, `.node-version`, `.python-version`, `.tool-versions`, `.fvmrc`): only what is written there, never guessed; `unfilled_docs` — `docs/*.md` still identical to the template (installed and never edited) | nothing |
| `plan [--config FILE]` | the actions `apply` would take, conflicts, unresolved placeholders, notes; with a `--config` other than the project's, the unified diff against `.teamwright/config.yml` first (`--json` → `config_diff`) | nothing |
| `apply [--config FILE]` | see below; `--config .teamwright/config.next.yml` prints the diff, applies and then removes the proposal file (`--json` → `removed_proposal`) | the project |
| `apply --accept PATH` (repeatable) | records the current content of a file the owner merged by hand (a `conflict` in `plan`): its hash and the hash of the template it was merged against go to `installed.json` under `@accepted`. `plan` then shows it as `accepted`, not `conflict`, until the file or the template changes. Only the accept is done, nothing else is applied; a path that is not a template conflict exits 1 | installed.json |
| `enforce` | sets `mode: enforce` in `.teamwright/config.yml`: YAML — the top-level `mode:` line is replaced (a trailing comment is kept) or inserted after `version:`; JSON — the key is rewritten and the file re-serialised | config.yml |
| `scan` | secret scan of every tracked and untracked, not ignored, file (whole tree outside git), with the pre-commit hook's built-in rules, and with gitleaks too when it is installed (the project's `.gitleaks.toml`, else the kit's: the same engine and rules as the hook; its findings are `secret-like`, rule `gitleaks:<id>`). Marker: `gitleaks:allow`. Findings are classified — `secret-like` (high), `config-placeholder`, `test-fixture`, `docs-example` (rules in `gates.md` › Secret scan) — with a summary per class (`--json` → `summary`, `blocking`, `findings[].class`); exit 1 only on secret-like findings. Each line is fed to the scanner as its own one-line hunk, so findings carry the exact path and line whatever the content (a line starting with `++ ` is content, not a header) | nothing |
| `check-commands [--config FILE] [--area NAME] [--timeout S]` | runs every configured area command once through `scripts/tw-run` (the project's copy, or the kit's before `apply`): first each `generate_command`, then `test`, `lint`, `api_test`, `e2e_ui`. Each gets `pass`, `fail` (non-zero exit, or timeout — default 900 s, the whole process group is killed) or `not-runnable` (exit 125–127: tool, docker or image missing; a tw-run config error; or an environment error, below). `git status` (with content hashes) is taken after code generation and after every check: a check that changes tracked files **inside its area's `workdir`** (the whole repository when the area has none) is a `fail` with `gate modifies tracked files: <paths>`; tracked files changed **outside** the workdir during the run are a note (`changed_outside_workdir` in JSON) — most likely someone edited them meanwhile, so run it in the foreground and edit nothing until it finishes; new untracked files are a note. Full output per command: `.teamwright/logs/check-commands/<area>.<key>.log`. Exit 1 unless all pass. `--dry-run` lists the commands | logs only |
| `next` | the router decision of `scripts/tw-next.py` for `/teamwright:flow` | nothing |
| `doctor [--scope repo\|contour\|runner] [--since X.Y.Z]` | `scripts/tw-doctor.py`: what the project and its contour still need (below) | nothing |
| `update [--apply] [--no-fetch]` | for `/teamwright:update`: `claude plugin marketplace update` and `claude plugin update` for the project's channel (skipped with `--no-fetch`), then `plan` — or with `--apply`, `apply` — from the newly installed copy (`installed_plugins.json`; `TW_PLUGINS_FILE`, `TW_CLAUDE` override), then that copy's doctor with `--since` the kit version the project had, so the manual steps of every version crossed are listed | with `--apply`: as `apply` |

`apply`, in order — each step is skipped when there is nothing to change, so a second run reports `0 changed`:

1. **Config.** When `--config` points outside the project, its text is written to `.teamwright/config.yml`. A config without `mode` gets an explicit `mode: enforce` line, so the file always states the mode the gates apply. Lowering the mode (`enforce` in the project, `gate-first` in the new config) is refused with exit 1 unless the owner runs the installer outside Claude Code with `TEAMWRIGHT_OWNER=1` (ignored when `CLAUDECODE` is set, i.e. inside any Claude Code tool call), or edits the file by hand. `plan` and `apply` end with the effective mode (`mode: enforce (gates block)`; `--json` → `mode`).
2. **Template files** (`template/**` and `docs/process/*.md`, without `__pycache__` and `config.example.yml`). Placeholders `{{NAME}}` are rendered from the config; `developer.md` and `test-writer.md` are rendered per area; the block between `<!-- teamwright:tools:begin -->` and `<!-- teamwright:tools:end -->` is filled from the chosen adapters. For an existing file:
   - identical → nothing;
   - written by the installer and unchanged since (hash in `.teamwright/installed.json`) → **update**;
   - contains both markers → only the block between them is re-rendered (**tools**), the rest of the file is left as it is; markers out of order (end before begin) → **conflict**, the file is not touched;
   - written by the installer, then edited → **kept-local**; a process document (`docs/process/*.md`) edited locally that lacks a section (heading) the kit's version has → **conflict** with the missing headings named: the project would run the new gates with the old instructions. Merge by hand, then `apply --accept <path>` (or once every heading is there it is kept-local again);
   - a project document that existed before install (`docs/requirements.md`, `open-questions.md`, `plan.md`, `architecture.md`, `decisions.md` — e.g. written by `/teamwright:requirements` during init) → **kept-project**: the template only seeds these, the project's own content is never a conflict;
   - anything else → **conflict**: not touched, listed for the `adopt` command to merge with the owner. After the merge, `apply --accept <path>` records it (**accepted**) so later runs stop reporting it; editing the file or a template change makes it a conflict again.

   Files the installer wrote earlier (listed in `.teamwright/installed.json`) that the config no longer produces — e.g. `developer-backend.md` after going from two areas to one — are **stale**: removed by `apply` when unchanged since install (hash matches), otherwise a **conflict** (kept, for the owner to delete or keep).
3. **`.claude/settings.json`** is merged: missing `env` keys and deny rules are added (existing values win), each teamwright hook command is added once per event (into the group with the same matcher, or a new group). The plugin is enabled (`enabledPlugins`) and its marketplace named (`extraKnownMarketplaces`), so Claude Code offers both on a fresh clone; the source is the one Claude Code already knows for the marketplace when it is GitHub, git or a URL, otherwise the `origin` of a local checkout (GitHub, or a `.git` URL without credentials) with its branch when that is not the default. No shareable source → a note. An existing entry, including a disabled plugin, is kept. Nothing is removed or reordered. Invalid JSON → conflict.
   **`.teamwright/installed.json`** records the plugin and version that installed the project under `@kit` (**kit-version** when it changes); `scripts/hooks/session-check.sh` compares it with the plugin installed on the machine.
4. **`.mcp.json`**: servers of the chosen adapters are added under `mcpServers`; an existing server with the same name is kept as it is (reported when it differs). Invalid JSON → conflict.
5. **Git hooks**: `core.hooksPath = scripts/hooks` and the local-state lines of `.gitignore` (the list from `template/scripts/install-hooks.sh`). A `core.hooksPath` already set to something else (another hook manager) → conflict. Existing `.git/hooks/*` are reported: `core.hooksPath` disables them.

**Environment errors (heuristics).** A command that exits non-zero is `not-runnable` instead of `fail` when its output matches one of these patterns, because it could not exercise the code at all; the reason is `environment (<kind>): <matching line>` and JSON carries `environment: <kind>`:

| Kind | Matches (case-insensitive unless noted) |
|---|---|
| service not reachable | `ECONNREFUSED`, `connection refused`, `could not connect to server`, `Can't reach database server`, Prisma `P1001`, `getaddrinfo ENOTFOUND` / `EAI_AGAIN`, `Name or service not known`, `Temporary failure in name resolution` |
| docker unavailable | `Cannot connect to the Docker daemon`, `docker: not found`, `permission denied while trying to connect to the Docker daemon` |
| missing binary | a shell's `<name>: command not found` / `<name>: not found` (case-sensitive), `executable file not found in $PATH`, `spawn <x> ENOENT` |
| no device | `No devices found` / `No connected devices`, `no devices/emulators found`, `error: device not found`, `No supported devices`, `No booted simulator` |

First match wins. The patterns are specific on purpose (a test that fails with "404: not found" stays `fail`), but they are heuristics: a test suite whose own assertions print "connection refused" would be misread — read the log when the reason looks wrong.

Exit codes: 0 on success, conflicts included (they are in the output, `--json` → `conflicts`); 1 for an invalid or missing config; `scan` 1 on secret-like findings; `check-commands` 1 unless every command passes; `apply --accept` 1 for a path that is not a template conflict.

## tw-run: one command, the area's toolchain

`template/scripts/tw-run` is installed into every project as `scripts/tw-run`:

```bash
scripts/tw-run <area> -- <cmd> [args...]          # e.g. scripts/tw-run app -- flutter test
scripts/tw-run <area> -- '<shell string>' [args]  # chains are passed as one string
```

It reads the area from `.teamwright/config.yml` and runs the command with `sh -c` (extra
arguments are appended, so `{{TEST_COMMAND}} test/a_test.dart` works):

- `runner: host` (default): in `<root>/<workdir>`.
- `runner: docker`: `docker run --rm -u $(id -u):$(id -g) -v <root>:/work -w /work/<workdir>
  -e HOME=/tw-home -v <root>/.teamwright/cache/<area>/home:/tw-home <image> sh -c ...`.
  Files the command writes belong to the caller (no `chown`). `cache:` entries that are
  relative live in that persisted `$HOME` (e.g. `.pub-cache`); absolute ones get their own
  directory under `.teamwright/cache/<area>/`. `.teamwright/cache/` is gitignored. Use the
  image CI already uses, so a local run and CI agree.

Exit code is the command's; 127 when docker is missing, 2 on a usage or config error.
`TW_DOCKER` selects a docker-compatible binary (e.g. podman), `TW_DOCKER_ARGS` adds `docker
run` arguments, `TW_RUN_PRINT=1` prints the command instead of running it,
`TEAMWRIGHT_ROOT` / `TEAMWRIGHT_CONFIG` point at another root or config (used by
`check-commands`). Killing `tw-run` on a timeout stops the docker client; a container that
ignores it keeps running until it ends (`--rm` removes it).

**Rendering.** Per-area commands (`test_command`, `lint_command`, `api_test_command`,
`e2e_ui_command`, `generate_command`, area `gate_command`) are written bare in the config
and rendered into the roles as `scripts/tw-run <area> -- <cmd>`; a command with shell syntax
(`&&`, `|`, quotes, `$`) is quoted as one string. A command already starting with
`scripts/tw-run` is a config error. The top-level `gate_command` is rendered as written:
make it a chain of `scripts/tw-run <area> -- ...` calls or a Makefile target that uses them.
`generate_command` (codegen, e.g. localisation or ORM clients) runs separately before the
checks; a check must not modify tracked files.

## tw-gate: the full gate, once per state of the code

`template/scripts/tw-gate` is installed into every project as `scripts/tw-gate`:

```bash
scripts/tw-gate <area>|--top [--fresh]       # run (or reuse) a gate
scripts/tw-gate --for-task <ID>              # which gates the task's changes need
scripts/tw-gate --for-diff <base>            # the same since a commit
scripts/tw-gate --stop <area>|--top          # stop a running gate
```

It reads the area from `.teamwright/config.yml` with the same parser and the same keys the
role files are rendered from: `generate_command` (if any), then the area's `gate_command`,
both through `scripts/tw-run`; without an area `gate_command`, the top-level one as written
from the root. Full output goes to `.teamwright/logs/gate/` (or `$TEAMWRIGHT_LOG_DIR/gate/`)
with a JSON record of the run; a PASS is reused when the content of the area's files (a git
tree id of HEAD plus uncommitted and untracked changes, restricted to the area's
`source_dirs`, `test_dirs`, `workdir`, dependency manifests, the config, the gate scripts
and files the commands name; the whole tree for an area without dirs) and the command are
the same and did not change during the run. The run is detached (own process group) and
waited for up to `TW_WAIT_SECONDS` (540): past that it prints `RUNNING: …` and exits **75**,
and the same command again attaches to it. Exit code is the gate's; 75 still running; 2 on a
usage or config error.
What it records and when it reruns: [gates.md](gates.md#gate-runs-tw-gate).

## tw-post-release: what waits for after the first release

`template/scripts/tw-post-release` is installed as `scripts/tw-post-release`. It reads the open follow-up lines marked `[post-release]` in `docs/tasks/<ID>.follow-ups/*.md` and writes `docs/post-release.md`: one section per severity, highest first, each line with its task and file. The lines stay the record — `/teamwright:metrics` counts them, marked or not (`open_post_release_end`); the file is generated, never edited. `--stdout` prints without writing; `--check` exits 1 when the file is missing or stale (a CI step). With `process.profile: fast` the review stage marks every follow-up it writes, and the developer writes its scope additions as marked lines in `docs/tasks/<ID>.follow-ups/dev.md`.

## tw-mutants: a task's mutant catalog, in one runner start

`template/scripts/tw-mutants` is installed into every project as `scripts/tw-mutants`:

```bash
scripts/tw-mutants <area> <ID> --tree <throwaway copy> [--check] [--only <name>]
scripts/tw-mutants <area> --tree <throwaway copy> --prepare   # generated code only
```

It reads `docs/tasks/<ID>.<area>.mutants/` (else `docs/tasks/<ID>.mutants/`) from the working tree (one `.mutant` file per exact
replacement, with the guarantee it breaks, and `test-command`), checks every entry against
the copy, and runs the baseline and every mutant in one `scripts/tw-run <area>` start with
the copy as the project root. Exit 0 when no survivor breaks a guarantee, 1 when one does,
2 on a usage error or a stale entry, 3 on a red baseline, 4 when `generate_command` failed in
the copy, 75 while it still runs detached (the same command again attaches). The copy gets
the area's `generated` outputs (or runs `generate_command` when its inputs changed) and its
`copy_env`. Format, rules and stop rules:
[gates.md](gates.md#mutation-checks-tw-mutants).

## tw-progress.py: the progress report

`python3 scripts/tw-progress.py [--project PATH] [--json] [--sprint]` is read-only. It counts task records
by status, by `sprint:` (with the goal and pending forks of `docs/sprints/<N>.md`), by plan stage
(a task belongs to a stage of the `docs/plan.md` Stages table when it names one of the stage's
FR-NN; FRs no task names are listed) and by area (the configured area whose `source_dirs`,
`test_dirs` or `workdir` the task's `analysis.seam` names, longest directory first; unmatched
tasks are listed, not guessed). Done means `DONE`; `DEFERRED` is left out of percentages. The
next action, the ready queue and the owner decisions are the router's (`tw-next.py`).

`active_sprint` lists what is left in the active sprint: every task that names it in `sprint:` or
stands in its file's `## Tasks` table and is not `DONE`, with `problems` — an unresolved
`blocked_on`, `depends_on` tasks that are not `DONE`, a failed verification, seams shared with
another open task of the sprint or one in work outside it, a stalled, failed or stopped chain,
red CI on its pull request, a step the router gives the owner. `DEFERRED` tasks are listed with
`absorbed_by` and not counted. `--sprint` prints only this list. Records are read from this
checkout and its worktrees; unmerged `task/<ID>` and `tw/<ID>` branches, local or already fetched,
add `branch_status` when their record says another status and `branch_only` for a task known only
there. A branch whose record is already in this checkout's history (a squash merge) adds nothing.
The newest 50 such branches are read (`TEAMWRIGHT_PROGRESS_BRANCHES`); the script fetches nothing.

The optional, committed `.teamwright/progress.json` adapts it to a project: per-task `areas`,
`area_rules` (regex over the seam, then the task text), a `milestone` (named list of plan
stages) and an `extra_command` whose JSON is reported next to the counts — for work kept
outside task records. `.teamwright/progress.md` holds what the project adds to the report in
words. With `sources` (`[{"kind": "spec-kit", "glob": "specs/*/tasks.md"}]`) the spec tool's lists are
counted too: `total` is then both together, `overall` splits it into `records` and `spec_tool`, and
`by_feature` gives each feature its records, its items without a record, its own MVP and the items
where list and record disagree. An item a record stands for (`design_ref` names it) counts once, as
the record; an item's id is `<feature>:T033`, because the numbers restart in every feature. The router
warns about an open task whose seam names a feature's file while the task names no feature. Both
adaptation files are written by `/teamwright:progress --adapt` or the progress step of adopt and init,
from what the repository already has (an earlier progress command, the spec tool's task lists).

### The page: `--html [FILE]`

`tw-progress.py --html` writes one HTML file (default `.teamwright/logs/progress.html`, git-ignored) and
prints its path. It is the only option that writes, and it replaces only a page of its own. No agent takes part:
`scripts/tw-dashboard.py` collects, `scripts/tw-dashboard-page.py` renders, with fixed headings in the
project's `language` (English and Russian; others get English). Text from the records is escaped; the
page has no script and loads nothing.

| Number | Source and rule |
|---|---|
| Nearest stage | the first stage of `docs/plan.md` whose Status does not start with a word for delivered (`done`, `delivered`, `shipped`, `released`, `live`, `complete`, `closed`, `finished`) and that has open tasks or requirements without tasks. Its date is a day in the Target date cell (`2027-03-01` or `01.03.2027`). Without such a stage the first screen is about the whole backlog |
| Forecast of the stage | its open tasks and the open tasks they depend on, at the whole project's pace (the team works on it first) and with the stage's own growth since work on it began. A new task elsewhere does not move it |
| What holds it | the head of the longest `depends_on` chain in the stage, with every task that waits for it |
| For the team | `not-ready` items and uncommitted files; the rest of `tw-blockers.py` is the owner's |
| Additions to delivered stages | open tasks that reach a delivered stage and no undelivered one; the stage stays delivered |
| Later, for you | open Acceptance lines of the stage's tasks that name the owner or manual work, and their `verify_exception`, when the task is not in the owner's list yet |
| State of a task | the record here; a task its own branch has moved on, or that runs in the queue, is in work; done on a branch that is not merged is written, not done |
| To be on time | shown when the chance is under 85 %: the 85 % date, and the tasks that could leave the stage (not started, off the longest chain, nothing that stays waits for them) with the date without them |
| New this week | stages the plan calls delivered now and did not a week ago; then requirements complete for the first time. One of a delivered stage is not news again |
| Date of the whole backlog | not shown when the 50 % and 85 % dates are more than `max_spread_days` (91) apart, or the date moved more than that in a week |
| Done, scope per week | the transitions `tw-metrics` reads, else the `status:` history of `docs/tasks/<ID>.md`; a task is in the scope from its first commit until it is `DEFERRED` |
| Forecast | 4000 runs with a fixed seed: each week draws one of the last 12 complete weeks since the first done task, with its closed tasks and its net scope growth. Needs 8 weeks and 10 done tasks; no date when more than 15 % of the runs do not end within two years. Requirements without tasks are named as left out |
| Age of the work | from the first start to `CODE_COMPLETE`; the days after it are shown apart as waiting for the check |
| Usual time | the 85th percentile of cycle time over all done tasks, from 10 tasks |
| Waits for the owner | `tw-blockers.py`; a task counts as the owner's when an item names it. "Holds" counts the other tasks an answer frees. A blocked task whose reason says it was postponed by a numbered decision (`postponed ... decisions.md #N`) is listed apart and is not in the age of the work |
| Tasks of a stage | they name its FR-NN, their spec (`design_ref`, `feature`) does, or the Scope names their ids, alone or as a range (`T-001 ... T-007`); a task can count in several stages |
| A requirement works | a task that names it is `DONE`, and no task that names it, or whose spec does, is open (a `DEFERRED` one that was dropped leaves it unfinished). One reached only through a spec is shown as such and not judged |
| Quality, roles, cost | a cost known for under 80 % of the tasks of either period gives no trend; tasks done in the last 28 days against the 28 before. "Within chance": a permutation test at 10 %; under 5 tasks on a side, no verdict |
| Roles | reviewed tasks not sent back because of the role: to `ANALYSIS` (investigator), to `IN_PROGRESS` (developer), by a review with a `toothless-test` or `weakened-test` finding (test-writer), by acceptance or verify after an approval (reviewer) |
| Cost by role | tokens of each subagent in the hook journal, for the tasks it can be tied to; the main session is left out |

| Signal | Yellow | Red |
|---|---|---|
| Schedule | the target is met in under 85 % of the runs | under 50 %, or no date can be given while a target is set |
| Flow | the oldest task in work is past the usual time, or written code has waited for its check longer than that | twice the usual time, or a chain of the autonomous queue is stopped, failed or dead |
| Quality | first-pass acceptance under `first_pass_ok` (75), or open follow-ups grew | under `first_pass_bad` (50) |
| Decisions | something waits for the owner | one item holds `holds_bad` (3) tasks or more |

Without data a signal is grey, never green: Flow too, when nothing is in work or GitHub did not answer. The target is `dashboard.target_date` in
`.teamwright/progress.json`, else the deadline of `process.release`: it is for the whole backlog and is used when the nearest stage has no date.

## tw-blockers.py: what waits for a person

`python3 scripts/tw-blockers.py [--project PATH] [--json]` is read-only. It lists every item the
team cannot move by itself: unresolved rows of `docs/open-questions.md` (and ids named in
`blocked_on` but missing from the table) with the tasks whose `blocked_on` names them and those
that only mention them; tasks whose latest review verdict is `ESCALATE`; tasks whose latest
acceptance verdict is `NEEDS_OWNER`; `BLOCKED` tasks with a reason other than open questions;
`TODO` tasks with a free-text `blocked_on`; stale `blocked_on` (questions already answered);
uncommitted changes and unpushed commits. Each item gets a class from its text (credentials,
infrastructure, external, device, decision, other) and `unblocks`: its open tasks plus every
open task depending on them, directly or not. Items are ordered by the highest priority they
unblock, then how many. Task state and question status come from the router's readers
(`tw-next.py`), so both agree. `/teamwright:blockers` renders it and records the owner's answers.

## tw-groom.py: facts about the open backlog

`python3 scripts/tw-groom.py [--project PATH] [--json] [--old-days N]` is read-only. It flags the
open records worth reading before a sprint, each with its evidence: `possibly-done` (a `TODO` or
`BLOCKED` task named by a commit after its record last changed), `seam-changed` (its seam's files
changed since), `missing-path` (a seam path, or a `## Context` path with a line reference such as `app/a.py:12`, is gone), `no-seam`,
`settled` (`blocked_on` names only answered questions and closed tasks), `inherits-priority`, `old`
(the record unchanged for N days, default 90), `too-large` (a `from-follow-up` task over 10 open
items), `duplicate` (same title, or same class and an overlapping seam) and `absorbed-done` (a
`DEFERRED` task whose `absorbed_by` is `DONE`). Per stage of `docs/plan.md` (tasks belong to a
stage by the FR-NN they name): `stage-empty`, `release-stage-empty`, `frs-without-tasks`,
`plan-status-stale`, and `milestone-stage-missing` for a `.teamwright/progress.json` milestone
stage the plan no longer has. `tw-sprint.py` shows each candidate's findings (`groom`) and warns,
never excludes. It decides nothing: the owner says what happens to each record.
Also flagged: `nothing-left` (every Acceptance item checked, no open follow-up or dependency, and
the task not finished), `depends-on-deferred` (waits for a task nobody works on) and
`dropped-no-decision` (`dropped:` names no row of `docs/decisions.md`). `remaining` in the JSON
holds, per open task, its open Acceptance items by number, open follow-ups and dependencies.

`--check FILE|-` takes the proposals of `/teamwright:groom` as a JSON list and says which may go
to the owner. Refused: evidence that does not exist (a commit not on this branch, a path or line
not in the tree, an unknown task), a target that is missing or `DEFERRED`, a loop of targets, two
proposals for one task. A `done` without evidence for every Acceptance item becomes `narrow`. It
checks that evidence exists, not that it proves the point: that is the second agent's and the
owner's part. What the owner turned down is kept in `docs/tasks/_groom-dismissed.jsonl` with a
fingerprint of the record and its seam, and is not proposed again until either changes.

`requirements` in the JSON holds each FR-NN of section 4 of `docs/requirements.md` with its tasks
and findings: `fr-no-task`, `fr-unverified` (its tasks are `DONE` with no tests written and no
`PASS` verify record), `fr-decided-since` (a decision newer than its line names it, by `git
blame`), `fr-open-question`, `retired-no-decision`. Open tasks get `names-retired-fr` and
`names-unknown-fr`. `null` without the file. Proposals for an FR-NN (`after-release`, `retire`,
`rework`, `task`, `ask`, `keep`) go through the same `--check`; evidence may be `decisions.md #N`.

A line `Retired:` in section 4 opens the list of requirements the owner no longer wants, a line
`After release:` those that wait. `tw-next.py` (`requirements`) is the reader the kit's scripts
share; `scripts/tw-req` and `tw-metrics` read the same two lines.

## tw-ready.py: may the contour take this task

`python3 scripts/tw-ready.py check [ID ...]` says what each task still lacks to be finished with
nobody to ask: a filled Acceptance with a `Failure branch:` line, `surface`, no unanswered OQ-NN, a
readiness check of this version of the record. `record ID --questions FILE` writes that check,
`docs/tasks/<ID>.ready.json`, after the dry run of `/teamwright:sprint`: each question needs an
answer and a place in the record where a stage reads it. `--approved` (with
`process.stages.analyze.where: local`) and `--anyway` need the owner's own recorded answer; at a
terminal outside Claude Code the person is the owner. Agents cannot write the file (state guard).

The hash covers the title, type, kind, dependencies, surface, Context, Acceptance, Rollback and
Autonomy (without Assumptions), not the status or what the stages write. An approval also covers the
`analysis` block and the files its evidence and seam name.

`tw-sprint.py issues --start` and the router's `headless` both ask it. The router asks before the
first stage of a chain only: a task past analysis goes on, so with `where: any` a label set by hand
on a task that was analysed in a session is not checked. Inside a job (`CI`, `GITHUB_ACTIONS`,
`GITLAB_CI` or `TEAMWRIGHT_HEADLESS`) the stage command refuses such a task too.

## tw-doctor.py: what is still missing

`python3 scripts/tw-doctor.py [--project PATH] [--json] [--scope repo|contour|runner ...] [--since X.Y.Z]`
(also `tw-install.py doctor`) is read-only. "In sync" from `plan` says the kit files match; the
doctor says whether the project, and its autonomous contour, can run. Each requirement is one
check with an `id`, a `state` (`ok`, `missing`, `warn`, `unknown` - could not be checked, the
evidence says why -, `manual` - no check can tell, a person confirms -, `n/a`), a `class` (`agent`
may fix it, `owner-action`, `owner-decision`), `why`, the exact `fix` and the `evidence`.

| Scope | Checks |
|---|---|
| `repo` | `config`; `kit-version` (the project's kit older than the plugin); `git-hooks` (`core.hooksPath`); `setting:<key>` for each process key left at its default whose recommended value differs; `gate-budget` (with `process.gate.budget_seconds`: each area's median gate time against it, the slowest named; `unknown` before any run is logged); `gitleaks` and `docker-image:<image>` of each docker area on this machine (docker itself failing is `unknown`); `manual:<version>:<n>`, the "What to do by hand" lines of the CHANGELOG for each version after `--since` (default: the kit in `installed.json`; none without one), a line that only says to run `/teamwright:update` left out |
| `contour` | `contour-workflow` (a workflow under `.github/workflows` runs `tw-next.py` or a `/teamwright:` stage; none is a decision, not a fault); in it `workflow-kit` (`TEAMWRIGHT_KIT` or `--plugin-dir`), `workflow-hooks` (`install-hooks.sh`), `workflow-allowed-bots` (with `claude-code-action`), `workflow-ci-dispatch` (`gh workflow run <ci> ... --ref`), `workflow-scrub` (`CLAUDE_CODE_SUBPROCESS_ENV_SCRUB` with a docker area: the sandbox masks the docker socket). Through `gh`: `model-secret` (the secrets the workflow names, else `ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN`; repository, the job's `environment:` and organisation secrets count), `labels` (`teamwright` and every `tw:*` the workflow names), `branch-protection` of the default branch (classic protection, or a ruleset with `pull_request` or `update`; else 404 → missing, 403 → warn: not on this plan, TM-16 stays open), `runner-online` (each self-hosted `runs-on` label set - scalar, list or a group's `labels:`, matched ignoring case - has an online repository or organisation runner; runners that could not be listed give `unknown`), `runner-shared` (another workflow whose `runs-on` the same runner serves, with the secrets it names) |
| `runner` | run on the runner host: `runner-kit` (`TEAMWRIGHT_KIT` points at a kit), `gitleaks`, `docker-image:<image>` |

Default scopes: `repo` and `contour`; with no contour workflow the `gh` checks are skipped unless
`--scope contour` asks. `gh` missing or not logged in gives `unknown`, never `ok`. Exit 0 with a
report; 2 when the project is not a directory. `TW_GH` and `TW_DOCKER` override the binaries.
`/teamwright:status` shows the checks that are not `ok` and a contour row, `/teamwright:adopt`
lists them in its report, `/teamwright:update` shows the manual steps of the versions it crossed,
and `/teamwright:sprint` stops on a `missing` or `unknown` contour check before offering a sprint.

## tw-github.py: the autonomous queue

`python3 scripts/tw-github.py [--project PATH] [--json]` is read-only and calls `gh`. Open Issues
labelled `teamwright` get a state from their `tw:*` label and the unfinished `teamwright-agent.yml`
runs: `queued`, `running`, `stalled` (a stage label, no run alive), `stopped`, `failed`, `finished`.
It also lists open pull requests from `task/T-NNN`, marking one with no checks at all (`no_checks`),
and Issues named after a task without the label, except tasks already `DONE`.

A pull request a workflow opened with the default `GITHUB_TOKEN` starts no other workflow, so a
chain's branch can reach the owner with no CI. The kit ships no workflow: in the project's contour
push with an App or personal token, or run CI by `gh workflow run <ci> --ref task/<ID>` as the
chain's last step (`docs/usage.md` has the step; neither way has been tried on a live contour yet). Until then `/teamwright:sprint`, `/teamwright:blockers` and `/teamwright:progress`
say that nothing checked the branch.
`gh` missing or without an answer gives `checked: false` and the reason, never an empty queue; a
project with no GitHub remote gives `applicable: false`. Both `tw-blockers.py` and `tw-progress.py`
read it.

## tw-next.py: the flow router

`python3 scripts/tw-next.py [--project PATH] [--json] [--pass IDS] [--stage STAGE [--task IDS]]` (also `tw-install.py next`) is read-only
and deterministic. It reads `docs/tasks/*.md` (status, priority, `depends_on`, `deploys`,
`surface`, `blocked_on`), the latest round in `<ID>.reviews/` (verdict) and `<ID>.verify/`
(result), `.teamwright/current-task`, the last `Stop` in `.teamwright/logs/outcomes.jsonl`
(outcome `interrupted`), the mode, `TEAMWRIGHT_PAUSE`, and git (tracked changes, unpushed
commits). It parses records with the project's installed `scripts/hooks/_task.py` (the
gates run the same code); a helper that copy lacks — the plugin was updated without
`tw-install.py apply` — is taken from the plugin's own copy, and `warnings` says
`install drift: … (missing: …)` with the command that updates the project. The same
warning names a `scripts/hooks/_hookio.py` without helpers the plugin's has (an install
before stamps) and an `@kit` version in `installed.json` older than the plugin's; any of
the three sets `install_drift` and **`headless.run` false**: an autonomous job on hooks
older than the plugin would run without the gates it documents. First match wins:

| # | Situation | `action` |
|---|---|---|
| 0 | `TEAMWRIGHT_PAUSE` exists | `paused` (reason names what would be next) |
| 1 | tracked changes in the tree (the current task, else the single active one), or the last `Stop` was `interrupted` | `resume` that task; changes and no single active task → `decide`. A current task on a clean tree is not a resume |
| 2 | `ANALYSIS` / `IN_PROGRESS` | `continue` (role problem-investigator; in `IN_PROGRESS` by stage: test-writer for `red-tests`, developer for `implement`) |
| 3 | `NEEDS_REVIEW` | `review` (code-reviewer); latest verdict APPROVE → `continue` (to CODE_COMPLETE), ESCALATE → `decide`, or the next round when a row of `docs/decisions.md` for the task, decided by the owner, is newer than the record; REJECT_RECURRENCE → `continue` (defer) |
| 4 | `CODE_COMPLETE` / `DEPLOYED` without a PASS verify — a `CODE_COMPLETE` task that deploys only once its code is on the delivery branch (`<remote>/HEAD`, else `/main` / `/master` of the remote the current branch's upstream names, else the only remote, else `origin`; no such ref = nothing to wait for) — its last code commit merged, or its changes there after a rebase, cherry-pick or squash merge (same patch id, or every file the commit touches has there its content in the commit or at `HEAD`) — i.e. after DRAIN | `verify` (task-validator); PASS → `continue`; `deploys: false` and surface `none` → `continue` (close); `VERIFY_FAIL` → `reanalyze` |
| 5 | `BLOCKED` with `blocked_on` naming the owner, a decision or an open question (or empty) | `decide` |
| 5a | (main tree) a task in another worktree on a branch that names it — `tw/<ID>` (`/teamwright:parallel`) or `task/<ID>[-…]`, pattern `$TEAMWRIGHT_TASK_BRANCH_RE` — whose record in that worktree is `CODE_COMPLETE` or later | `merge` (`/teamwright:parallel` for `tw/`, else the branch and the worktree path); tasks in worktrees are otherwise skipped, and their state in `tasks` comes from the worktree's record (`in_worktree`, `branch`) |
| 6 | ready `TODO`: `depends_on` all DONE or VERIFIED (or also CODE_COMPLETE / DEPLOYED with `process.ready.after: code_complete`), and `blocked_on` empty or naming only open questions marked `answered` / `dropped` (or `closed` / `resolved` / `done`) in `docs/open-questions.md`; ordered by effective priority, then (with `process.ready.sprint_first`) the tasks of the active sprint file, then the number of open tasks it unblocks, then id | `start` (owner picks; others in `alternatives`; `process.autonomy.start: auto` → `ask_owner: false`) |
| 6a | with `--pass IDS`: no ready task fits the pass cap (`process.batch.max_tasks`, lowered by the `by_priority` cap of every task in the pass) | `stop` (end the pass); `budget` reports taken / limit / left |
| 7 | unpushed commits — on the delivery branch: ahead of its upstream; on any other branch (a `wip/` branch of an autonomous run, a task branch): not on the delivery branch (`state.delivery_ref`), since that branch's own upstream is even after every push | `decide` (push; the reason names the tasks that deploy and wait for it to be verified); otherwise `idle` |

In a worktree on such a branch the router answers only for that task and ends `idle` once it is `CODE_COMPLETE`: no push and no verification there. `tw-progress.py` reads those tasks from their worktrees the same way, so their area comes from the analysis written there. The output also carries `settings` (effective `process:` values, `explicit` keys) and `parallel` (`own`, `elsewhere`, `worktrees`: path, branch and status per task).

**Stages.** Every task-bound decision carries `stage`: `analyze` (ready `TODO`, `ANALYSIS`, `VERIFY_FAIL`), `red-tests` / `implement` (inside `IN_PROGRESS`: the task's `stage:` field checked against the evidence — `## Tests` filled = red tests written; a field behind the evidence wins (`red-tests` with the tests filled: sent back to its tests), a field ahead of it loses (`implement` without tests → `red-tests`) and `warnings` says so; no field = the evidence), `review` (`NEEDS_REVIEW`), `verify` (`CODE_COMPLETE`, `DEPLOYED`, `VERIFIED`). `process.stages.<stage>` holds a stage back while other work is due: it is due when `min` tasks wait there, a task of effective priority P0/P1 waits, or the oldest waiting task's record changed more than `max_wait_hours` ago (last commit, or the file time when uncommitted); thresholds only hold a stage back, they never rank due stages by queue length; a held candidate moves behind the last due piece of work (owner decisions keep their place) and its reason ends `(held: …)`; with no due work, nothing is held. `work_available` (any `resume`, `continue`, `review`, `verify`, `reanalyze`, `start`, `merge`) is that single predicate, and also what makes `idle` idle. For the chosen stage the output adds `batch` (the router's default: the first candidates up to `process.stages.<stage>.batch`, `start`s kept within the `--pass` budget), `batch_cap`, `candidates` (every task waiting there, in router order: `priority`, `effective_priority`, `unblocks`, `depends_on`, `seam_paths`, `areas` from the config's `source_dirs`/`test_dirs`/`workdir`, `size` — seam paths, Acceptance items, review rounds — `overlaps`, by tw-parallel.py's seam rule, and `depends_on_candidates`), `model` (`process.models.<stage>`, `null` = the role files), `command` (`/teamwright:<stage> <batch>`, `/teamwright:parallel merge <ID>`, or `null`), `stages` (per stage: `waiting`, `due`, `why`, `batch`, `min`, `max_wait_hours`, `model`), `select` (`process.router.select`; with `agent` the router leaves `candidates` and `batch` empty — also in `request`, unless `--task` names the tasks — and `command` carries no ids), `decisions` (every owner decision in router order: `task`, `reason`) and `headless` (`run`, `prompt`, `model`, `stage`, `task`, `reason`, `note`, `decisions`: what a CI job runs for one stage). `headless` differs from the interactive answer on purpose: an owner decision does not stop the chain while other work is available — the job takes the first piece of work in router order (a `start` only with `process.autonomy.start: auto`: nobody answers the start question in CI), its `prompt` is the bare stage command (`/teamwright:<stage>`, no ids: the stage session asks the router and picks its batch from the candidates), and the decisions are reported. `run` is false only when no such work is left, the team is paused, the tree holds uncommitted changes of no task, or a pass ended (`stop`). `--brief` (implies `--json`) prints what a stage session needs — `request` first, action, stage, batch, model, command, compact candidates (at most max(8, 2 × the batch cap), `candidates_total`), per-stage counts, `counts` by status, decisions, warnings, headless, alternatives, settings, a compact state (mode, branch, dirty, unpushed, delivery ref, pause, current and interrupted task, `wip_waiting`) — and no task list; the stage commands, `/teamwright:router` and `/teamwright:flow` read it. The full JSON puts `request` first as well, lists only open tasks in `tasks` (DONE and DEFERRED are counted in `counts`). `--stage S [--task IDS]` adds `request` for a stage command: `ok`, `batch`, `batch_cap`, `candidates`, `model`, `warnings`, and when refused a `hint` naming the command to run instead (another stage, the unfinished work in the tree, the pause); an explicit stage ignores `min`. Tasks named with `--task` are ordered so that a task goes after one it depends on, capped at the stage's batch (the rest is dropped with a warning), and pairs whose seams overlap are named in `warnings`.

Within a step, tasks are ordered by priority (P0 first), then id. **Priority inheritance** (step 6): a task inherits the highest priority among the open tasks that depend on it, directly or transitively, and the reason says so (`inherits P1 from T-010, which depends on it`) — otherwise a P1 task waits behind unrelated P2 work while its own P2 prerequisite is never picked. **Warnings** (`warnings` in JSON, `warning:` lines in the summary): a task whose body mentions an unresolved `OQ-NN` while `blocked_on` is empty (set `blocked_on: OQ-NN` if the question must be answered first), a `blocked_on` that names only questions already answered (clear it), and **render drift** — a rendered file (AGENTS.md, a role file) edited locally whose settings line still carries a value other than `process:` in the config (`tw-process.py`, `render_drift`). After two acceptance `FAIL` rounds in a row the `verify` reason says the next round is `method: sweep` or `NEEDS_OWNER`. Untracked files alone do not
trigger `resume`. JSON: `action`, `task` (id or null), `reason`, `role`, `ask_owner`,
`alternatives` (up to 5 other applicable decisions in the same order), `state` (mode, pause,
branch, dirty files, current task, unpushed count), `tasks` (with `ready`, `blockers`,
`effective_priority`) and `warnings`. Without
`--json` it prints a one-screen summary.

## Config: `.teamwright/config.yml`

Example with every field: `template/.teamwright/config.example.yml`.

| Key | Type | Required | Meaning |
|---|---|---|---|
| `version` | int | yes | config schema version, `1` |
| `process_version` | string | no | teamwright process/principles version the project follows |
| `mode` | `gate-first` \| `enforce` | no (default `enforce`) | `gate-first`: analysis, review and verify gates warn (message to the user and the model) instead of blocking; `enforce`: they block. Git hooks are the same in both modes. Only an explicit `gate-first` warns: a missing, unknown or unreadable mode is `enforce`, in the installer and in the gates alike (both read the file with `scripts/hooks/_config.py`, YAML subset or JSON). Agents cannot change this file (see the state guard in `gates.md`) |
| `areas` | list of maps | yes, ≥1 | code areas; each needs `name` (lower-case, digits, `-`, `_`) |
| `areas[].source_dirs` | list | no | `{{SOURCE_DIRS}}`; with `test_dirs` and `workdir`, also the area's scope for `scripts/tw-gate`: its cache key and which tasks need its gate (`--for-task`) |
| `areas[].test_command`, `lint_command`, `api_test_command`, `e2e_ui_command` | string | no | `{{TEST_COMMAND}}` etc., written bare and rendered as `scripts/tw-run <area> -- <cmd>`; `""` renders as `n/a` |
| `areas[].test_select_command` | string with `{tests}` | no | the area's test command for chosen tests, run by `scripts/tw-test <area> <tests>`: `{tests}` becomes the selectors, shell-quoted; workers stay in the string, e.g. `"pytest -q -n ${PYTEST_WORKERS:-4} {tests}"`. Without it tw-test appends the selectors to `test_command`. Written bare (no `scripts/tw-run`) |
| `areas[].generate_command` | string | no | codegen run before the checks (by `check-commands`, and by the developer before the gate) |
| `areas[].generated` | list | no | the outputs of `generate_command`, relative to the project root: `scripts/tw-mutants` copies them from the working tree into a throwaway copy when the copy's inputs are unchanged, instead of generating there |
| `areas[].generate_inputs` | list | no | the paths `generate_command` reads (default: the whole tree); compared between the copy and the working tree |
| `areas[].copy_env` | map | no | environment for runs in a throwaway copy (`TW_RUN_COPY=1`, set by `scripts/tw-mutants`), e.g. `CARGO_TARGET_DIR: "{cache}/target"`; `{cache}` = `.teamwright/cache/<area>/copy` of the main checkout (`/tw-copy-cache` inside docker) |
| `areas[].ci_workflow` | string | no | the CI workflow that runs tests of this area the host cannot (another platform): the flow confirms red and green with a run on a `wip/<ID>` branch, which pre-push does not treat as a delivery; CI must trigger on `wip/**` |
| `areas[].ci_gate` | string | no | a CI workflow file (e.g. `ci.yml`) that runs this area's full gate: `scripts/tw-gate` takes its green run at HEAD as the PASS, on a clean tree with `.github/workflows` as on the delivery branch ([gates.md](gates.md#a-green-ci-run-in-place-of-the-gate)) |
| `areas[].runner` | `host` \| `docker` | no (default `host`) | where `scripts/tw-run` runs the area's commands |
| `areas[].image` | string | yes with `docker` | container image, preferably the one CI uses |
| `areas[].e2e_ui_runner` | `host` \| `docker` | no (default: `runner`) | where the area's `e2e_ui_command` alone runs — a docker area whose UI runner and device are on the host (Maestro, an emulator). `scripts/tw-run` matches the command by its text (extra arguments allowed); every other command of the area keeps `runner` |
| `areas[].cache` | list | no | cache directories persisted between docker runs (relative = in `$HOME`) |
| `areas[].workdir` | string | no | repo-relative directory the commands run in (no `..`) |
| `areas[].stack`, `conventions`, `test_framework`, `test_dirs`, `test_helpers`, `gate_command` | string / list | no | optional per-area placeholders |
| `areas[].eval_command`, `eval_paths`, `eval_threshold`, `eval_repeats`, `eval_case_share`, `eval_tolerance`, `latency_p95_ms`, `cost_per_case_usd`, `eval_env` | string, lists, numbers | no; `eval_paths` with `eval_command` | the evals of an area that calls a model, run by `scripts/tw-eval` and required by the review gate when a file under `eval_paths` changed ([gates.md](gates.md#evals-tw-eval)). Defaults: threshold 0.9, 3 repeats, a case passes at 0.66 of its runs, tolerance 0.02 below the baseline, no budgets |
| `gate_command` | string | yes in practice | aggregate gate, `{{GATE_COMMAND}}` |
| `version_check`, `verify_environments` | string | no | task-validator placeholders |
| `tools.<capability>` | provider name \| `none` | no | capabilities: `spec`, `context`, `docs`, `ui_verify`, `api_verify`, `sca`, `sast`; adapter `providers/<capability>/<provider>.md` |
| `security` | mapping: `threshold` (`low` \| `medium` \| `high` \| `critical`, default `high`), `sca_command` (with `{dir}`), `sca_format` (`osv` \| `lines`), `sast_command` (with `{dir}`), `sast_format` (`semgrep` \| `lines`) | no | the dependency audit and static analysis of `scripts/tw-sec` and the review gate (gates.md, Dependency audit); accepted findings: `.teamwright/sec-exceptions.yml`, the owner's |
| `llm` | mapping: `provider` (`claude` \| a key of `providers`), `stages` (stage → provider), `providers.<name>`: `models` (`opus`/`sonnet`/`haiku` → model name), `timeout_ms`, `prices` | no | the model provider of the contour's stage sessions; the router passes its name and alias mapping in `headless`, the workflow holds its endpoint and key (usage.md, Model provider). A stage on another provider takes an alias in `process.models`. An endpoint or a key in the config is refused |
| `ui_verify_deferred` | string | no | the owner's recorded decision to run without UI verification for now (e.g. `"decisions.md #6"`): `check-commands` notes the missing `e2e_ui_command` instead of reporting it as not runnable |
| `no_mcp` | list | no | capabilities whose provider's MCP server is not added to `.mcp.json` (the tool is used through its CLI only) |
| `test_runner_patterns` | list of regular expressions | no | more commands the test guard treats as test runs (matched against each simple command), e.g. `["^bin/run-specs( \|$)"]` |
| `sensitive_paths` | list of path patterns | no | paths agents may not read with Read, Grep or a shell command (`sensitive-guard.sh`); absent = the default list (`.env`, `.env.*`, keys, dumps, `secrets/**`), `[]` = off |
| `mcp_allow` | list of MCP server names | no | the servers allowed in `.mcp.json`; others are reported at session start and by the doctor. Absent = not compared |
| `risky_paths` | mapping `migration`, `api`, `config` → lists of path patterns | no | changes whose task needs a `## Rollback` section before `APPROVE` (`tw-gate --risky`); a kind given replaces its default (migrations dirs; OpenAPI, Swagger, proto, GraphQL files), `[]` turns it off; `config` has no default |
| `infra_paths` | list of path patterns | no | files a `change_kind: infra` task may change; replaces the default list (Terraform, Kubernetes, Helm, Ansible, Dockerfile, compose, CI workflows). `risky_paths.config` always counts ([lifecycle.md](lifecycle.md#kinds-of-change)) |
| `tooling_paths` | list of path patterns | no | files a `change_kind: tooling` task may change; replaces the default list ([lifecycle.md](lifecycle.md#kinds-of-change)) |
| `protected_paths` | list of path patterns | no | files that are always reviewed and never `tooling` or `tests`; added to the built-in list (CI workflows, hooks, role files, release and signing, migrations), e.g. the code that handles user data |
| `language` | string | no | language of generated project docs |
| `process.profile` | `standard` \| `fast` | no (default `standard`) | a set of defaults for the keys below; a key set in the config wins (`settings.from_profile` lists what the profile set). `fast`: `review.blocking: high`, `requirements.max_rounds: 1`, `requirements.max_fr: 8`, `sprints.max: 2`, `gate.budget_seconds: 300`, `release.prep: true`, `release.deadline_days: 10`. Per project; a product with exact calculations stays on `standard` |
| `process.requirements.max_rounds` | 1–5 | no (default 2) | roast rounds of `/teamwright:requirements` without a Blocker before the owner closes the remaining High findings |
| `process.requirements.max_fr` | 0–200 | no (default 0 = no limit) | functional requirements of the first release; past it the requirements skill asks which move to `After release` |
| `process.sprints.max` | 0–50 | no (default 0 = no limit) | sprints before the first release; another one is the owner's explicit decision in `/teamwright:sprint` |
| `process.release.prep` | bool | no (default `false`) | before the first release (no tag `release/first`), the router holds red-tests and implement behind one `decide` (`release_prep: true`) until every item of `docs/day0.md` (`- [ ]` open, `- [x]` done, `- [-]` n/a) is closed; analysis goes on |
| `process.release.deadline_days` | 0–365 | no (default 0 = none) | days to the first release from `release.start` or the first commit; the router's `release` block (`day`, `fr` done/total from section 4 of `docs/requirements.md` without its `After release` list, `open_tasks`, `scope_cut` past 60 % of the time under 60 % done) and a warning; never a gate |
| `process.release.start` | `YYYY-MM-DD` | no | start of the deadline count |
| `process.gate.budget_seconds` | 0–7200 | no (default 0 = off) | an area's gate time: doctor `gate-budget` compares the median of the area's last 5 real `tw-gate` runs (`<logs>/gate/runs.jsonl`, cached answers left out) and names the slowest gate |
| `process.review.blocking` | `low` \| `medium` \| `high` | no (default `low`) | from which severity a review finding returns the task; Critical and the categories `secret-leak`, `security`, `weakened-test`, `done-not-working`, `recurrence` always block. Set → the review gate checks the verdict against the record's findings table. `{{REVIEW_BLOCKING}}` |
| `process.review.always` | list of `docs`, `dependency` | no (default empty) | kinds of change this project reviews although the kind may go without a review ([lifecycle.md](lifecycle.md#kinds-of-change)) |
| `process.review.skip_tooling` | `decisions.md #N` | no (default empty) | the owner's decision that `change_kind: tooling` may close without a review in this project, outside protected paths ([lifecycle.md](lifecycle.md#kinds-of-change)) |
| `process.batch.max_tasks` | 1–5 | no (default 1) | tasks per `/teamwright:flow` pass, one after another. `{{BATCH_MAX_TASKS}}` |
| `process.batch.by_priority.P0`…`P3` | 1–5 | no (default P0 1, P1 1, P2 3, P3 3) | cap for a pass holding a task of that priority; the lowest wins; `tw-next.py --pass` applies it. `{{BATCH_BY_PRIORITY}}` |
| `process.batch.parallel` | 1–10 | no (default 1 = off) | tasks worked at the same time, each in its own worktree on `tw/<ID>` and its own session, when their seams do not overlap (`/teamwright:parallel`, `tw-parallel.py`). `/teamwright:parallel auto` (or a stage session holding analysed tasks) fills them itself: `tw-parallel.py prepare` copies and refreshes the context tool's index in each worktree, `launch` runs each worktree's stages headless — one `claude -p` session per stage — until `CODE_COMPLETE`, an owner decision or `TEAMWRIGHT_PAUSE`; state and log in `.teamwright/parallel/`. Environment: `TW_CLAUDE` (the Claude Code binary, default `claude`), `TEAMWRIGHT_CLAUDE_ARGS` (replaces the default arguments: `acceptEdits`, the tools a stage needs, no `git push`/`git merge`/`gh`, the autonomous-run note), `TW_PARALLEL_MAX_STAGES` (default 12), `TW_CONTEXT_INDEX_CMD` and `TW_CONTEXT_INDEX_TIMEOUT` (the index refresh). `{{BATCH_PARALLEL}}` |
| `process.autonomy.start` | `ask` \| `auto` | no (default `ask`) | `auto`: the router's `start` needs no owner answer. `{{AUTONOMY_START}}` |
| `process.autonomy.continue` | bool | no (default `false`) | the flow takes the next task after a barrier; push is asked once at the end of the pass. `{{AUTONOMY_CONTINUE}}` |
| `process.ready.after` | `verified` \| `code_complete` | no (default `verified`) | when a `depends_on` counts as finished for readiness: `VERIFIED`/`DONE`, or already `CODE_COMPLETE`/`DEPLOYED` (`tw-next.py`) |
| `process.ready.sprint_first` | bool | no (default `false`) | among ready tasks of equal effective priority, those in the `## Tasks` table of the active sprint file (the highest-numbered `docs/sprints/<N>.md`) start first; the router output's `sprint` names the file and its tasks (`tw-next.py` `active_sprint`) |
| `process.stages.<stage>.batch` | 1–10 | no (default 1) | `<stage>`: `analyze`, `red-tests`, `implement`, `review`, `verify`. Tasks one stage session takes, one after another (`tw-next.py` `batch_cap`) |
| `process.stages.<stage>.min` | 1–10 | no (default 1) | tasks waiting at the stage before the router runs it while other work is due; P0/P1 tasks and "nothing else to do" run it at once |
| `process.stages.<stage>.max_wait_hours` | 0–168 | no (default 0 = off) | the stage runs anyway once its oldest waiting task's record is this old |
| `process.models.<stage>` | `opus` \| `sonnet` \| `haiku` \| `fable` \| `claude-…` | no (default: unset) | model of the stage's role spawns (the agent tool's `model` parameter; the technical-writer keeps its file's model) and of a headless job; unset = each role file's `model:` |
| `process.router.select` | `script` \| `agent` | no (default `script`) | `script`: `tw-next.py` selects by status and counts, and lists the stage's candidates; the session only picks the batch from them. `agent`: the session reads the task records itself — more tokens, for task records the script cannot read |
| `process.flow.max_tasks_per_session` | 0–50 | no (default 2) | tasks one `/teamwright:flow` session works at any stage (`tw-next.py --worked`); then work on another task is `stop`, to continue in a fresh session. 0 = no limit |
| `process.questions.closed_patterns` | list of regular expressions | no | more status words of a closed question in `docs/open-questions.md`, matched at the start of the Status cell; English and Russian ones and a cell that is only a `→ decisions.md` link are built in (`tw-next.py` `oq_status`) |
| `process.test_guard` | `block` \| `warn` \| `off` | no (default `block`) | the test guard (`scripts/hooks/test-guard.sh`): refuses tests and gates run directly instead of through `scripts/tw-test`/`tw-gate`/`tw-mutants`, and test output piped into `tail`/`grep`. Its own switch, independent of `mode` — it blocks in `gate-first` too; `TW_TEST_GUARD` in the environment Claude Code starts with wins ([gates.md](gates.md#test-guard)) |

`process:` is a closed list: any other key fails validation. Missing keys are the behaviour before settings existed, except `test_guard` (new in 0.11.0, blocks by default) and `flow.max_tasks_per_session` (new in 0.17.0, 2 by default). Changed through `/teamwright:settings` (config.next.yml + `apply`), like every config change.

Placeholder rule: `{{NAME}}` → key `name` in the area being rendered, then at the top level; lists are joined with `, `. A per-area file (`developer-<area>.md`, `test-writer-<area>.md`) uses only its own area and the top level: when its area lacks the key, the placeholder stays as written and is reported as `unresolved` — it never takes another area's value. An area key used in a shared file (`AGENTS.md`, `CLAUDE.md`, `task-validator.md`, ...) renders as the single area's value, or `area: value; area: value`. An unknown key stays as written and is reported as `unresolved`.

**Format.** A JSON file with the same keys is accepted. The YAML reader is a small subset, enough for this file and adapter front matter: `key: value`, nesting by indentation, `- ` lists of scalars or maps, flow lists `[a, b]`, single or double quoted strings, `#` comments, and one-line JSON values (a value starting with `{` or `[`). Not supported: block scalars (`|`, `>`), anchors and aliases, multi-line flow values, multiple documents.

## Adapter front matter read by the installer

`mcp: none`, or `mcp:` with `name:` and `config:` (one-line JSON: the value under `mcpServers.<name>`), optionally `add:` (a `claude mcp add ...` line shown to the user). Without `config`, a ```json block containing `mcpServers.<name>` in `## Install` is used. `detect:` with `files:` and `commands:` lists feeds `inventory`. `## Rules for agents` (up to the next `## `) is injected verbatim as `### <capability>: <provider>`, in the order spec, context, docs, ui_verify, api_verify.
