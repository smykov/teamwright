# Design decisions

Why teamwright is shaped the way it is. Each entry: context → decision → why.

## A layer on top of Spec Kit, not a replacement

**Context.** Spec-driven tools already cover specify → plan → tasks well.
**Decision.** teamwright starts where the spec tool's task list ends: each task becomes a `docs/tasks/T-NNN.md` record with `design_ref`, and from there the lifecycle, review, verification and metrics are teamwright's. [Spec Kit](https://github.com/github/spec-kit) is the default spec provider; [Serena](https://github.com/oraios/serena) the default for code navigation.
**Why.** The gap in agentic development is not planning but what happens after: agents patching symptoms, unreviewed merges, "done" without evidence. Competing on planning would add nothing.

## The core workflow

**Decision.** A spec for large work → TDD → review that checks for recurrence → verification of the running system (API tests, or an end-to-end UI run) → metrics from git and logs. A recurrence sends the task back to the architecture level instead of accepting another patch.
**Why.** A defect class patched again and again in one place is a design problem; reviews that only look at the diff never see it.

## Three exits from a recurrence

**Decision.** A repeated defect class is resolved at one of three levels: (a) code — an invariant in one seam, via an `rca` task; (b) architecture — `/arch-review`, owner decision, and a new spec if the change crosses seams; (c) process — a versioned amendment of `PRINCIPLES.md`. Each exit ends in `docs/decisions.md`.
**Why.** "Fix the root cause" is not actionable without saying where the root lives.

## A verification gate

**Decision.** A task cannot reach `VERIFIED` or `DONE` without a `PASS` verify record for the current code, matching the task's `surface` (`api`, `ui`, `both`, `none`). `kind: manual` is allowed only with a recorded `verify_exception`. The UI record names the tool (Playwright, Flutter `integration_test`, Patrol, Maestro, …).
**Why.** Passing unit tests and an approving review say nothing about the deployed system. The evidence must be a test run, not a statement.

## Gates are deterministic hooks

**Decision.** Rules that matter are enforced by Claude Code hooks and git hooks reading task files and records, not by prompt instructions. Review identity is the reviewer's `session_id` + `agent_id`, and only a code-reviewer may write review records.
**Why.** Instructions drift as context grows; a hook either allows the action or it does not. Known bypasses (writing files from a script, `--no-verify`) are documented rather than hidden.

## Describe the target process, not the current practice

**Decision.** The kit encodes the process a team should run. When a project lacks something the process needs (for example end-to-end UI tests), the project is brought up to the kit, not the kit down to the project.
**Why.** A template fitted to one project's habits carries its workarounds into every other project.

## Distributed as a Claude Code plugin

**Decision.** The repository is its own plugin marketplace. `/teamwright:adopt` fits an existing project, `/teamwright:init` starts a new one, `/teamwright:flow` runs and resumes the task loop. Hooks are installed into the project, not globally. Adoption starts in gate-first mode; init ends in enforce, because a project built to the process has no legacy to excuse a red gate.
**Why.** Copying a template by hand does not scale and cannot be updated; a plugin can be installed with one command and re-applied on update without overwriting local edits.

## Tools are pluggable, the process is fixed

**Decision.** At onboarding the owner picks a provider per capability — `spec`, `context`, `docs`, `ui_verify`, `api_verify` — and missing MCP servers are installed with consent. The choice lives in `.teamwright/config.yml`; no hook depends on a tool.
**Why.** Projects differ in stack and tooling; the value is the process and its gates, which must survive a tool swap.

## Step parameters are settings, the pipeline is not

**Decision.** A closed list of parameters of fixed steps is set per project in `process:` of `.teamwright/config.yml`: the review blocking threshold, how many tasks a flow pass takes (per priority), and autonomy (start without asking, continue after a barrier). Statuses, roles, gates, records and the escalation rule do not change. Hooks and the router read the settings, so they are checked, not just written down; agents cannot edit the config, so an agent cannot loosen its own threshold. A missing key is the earlier behaviour.
**Why.** A pilot spent 46 % of its review rounds on send-backs while 127 of 192 findings were Low: one full round each — tests, developer, gate, a fresh reviewer — for style. Rewriting the role files locally does not survive a kit update; a fork of the process per project does not compare. A threshold the owner sets and the gate enforces keeps the pipeline common and its cost tunable, and metrics split at the date of the change show whether it helped (`/teamwright:improve`).

## A process profile is a set of defaults, not a second process

**Decision.** `process.profile: fast` sets defaults for keys that already exist — the review threshold at `high`, one requirements roast round, at most 8 functional requirements and 2 sprints before the first release, a 5-minute gate budget — and every key the config sets still wins. The profile is per project, never per task: a product with exact calculations (money, formulas, medicine) stays on `standard` as a whole. What `fast` does not touch: the analysis gate, red tests, the bite check, review, acceptance and the escalation rule.
**Why.** In one project a first release took weeks for a small offline app: 38 functional requirements, tasks waiting a median of six days, a gate that grew from 6 to 23 minutes, 119 open follow-ups. The time went to waiting and volume, not to the checks that caught defects (a `high` threshold halved send-backs without one returned task lacking a blocking finding). A named set of values keeps the pipeline the same in every project, so metrics compare across profiles, and the switch is an event in `/teamwright:metrics`. A per-task profile would need a second set of rules each gate reads per task — the kind of fork the step settings exist to avoid.

## Day 0 is a step before code, not a new stage

**Context.** In one project the store listing, the signing key, the privacy policy and the package id were found missing after the code was done: days of waiting at the end of a release that was otherwise ready.
**Decision.** This changes the process, not a parameter of it: with `process.release.prep` (on with `profile: fast`), before the first release the router holds red-tests and implement until every item of the project's `docs/day0.md` is done or marked `n/a` with a reason. It is not a sixth stage: no role, no record, no gate — an owner decision in the router's order, like a push. The kit ships a generic checklist; items for an app store are examples, and the project keeps its own. The tag `release/first` on the commit that went out ends it and is the one marker metrics count from (git, not a report).
**Why.** These items take calendar time nobody can compress at the end (account approval, a reviewed listing, a legal notice), and none of them is code. Holding only code keeps analysis moving while the owner closes them. A per-store stage would tie the kit to one kind of product.

## Parallel work is parallel sessions, not parallel agents in one tree

**Decision.** Tasks run at the same time only in separate git worktrees, each with its own Claude Code session, and only when their analysed seams do not overlap. The main session analyses, groups, merges (rebase, gate in the worktree, fast-forward) and pushes once.
**Why.** Every gate is per working tree: one active task, one journal, one set of ledgers that say who implemented and who reviewed. Running several tasks in one tree would mean teaching every gate about several active tasks, and a merge conflict or a red gate would hit tasks that never touched each other. A worktree per task keeps each guarantee as it is; the cost moves to the merge, which is done one branch at a time on a tested, rebased branch. Seams come from the analysis, so grouping happens after it — a seam that names no path runs alone.

## One stage per session, chosen by a script

**Decision.** The lifecycle is five stages — analyze, red-tests, implement, review, verify — and each can run in a session of its own (`/teamwright:router`, the stage commands, one stage per CI job), or all in one session (`/teamwright:flow`). The sub-stage inside `IN_PROGRESS` is a task field, `stage:`, written by the stage that finished its work and checked by the router against the evidence (`## Tests` filled): the field wins when it is behind the evidence (a send-back to the tests is a legal step back), the evidence when the field is ahead of it. Only the implement stage hands a task to review (a hook on the field). The router script does the selection by status and the counting per stage, holds a stage back by per-stage thresholds (`min`, `max_wait_hours`; P0/P1 and "nothing else to do" never wait — one `work_available` predicate), and lists the candidates of the chosen stage with their facts; the session picks the batch from them and says why. Implement includes the checks after the developer (failure-branch bite, gate, docs): a failed check is fixed in the same session.
**Why.** In a pipeline run as one long session per task, an autonomous job lost the whole task when it was cut, and context grew with every role. A team of agents run as separate stage sessions (one stage per session, fresh context, a model per stage class) kept each session short, and a deterministic "is there work" check stopped the scheduler from sleeping on a non-empty queue. Splitting implement from its checks was rejected: a red check in a new session rebuilds the context to fix one line. A stored stage alone can lie (an agent sets it without the tests), so it is a hint the evidence overrides; evidence alone cannot tell "tests written" from "tests started", so the field stays. Selection by the script costs no tokens and is the same every time; picking the batch needs judgement about seams and shared context, so that part stays with the agent, on the script's facts (`process.router.select: agent` hands the selection to the agent for task records the script cannot read).

## Toolchains can run in containers

**Decision.** Each area's commands run on the host or in Docker (`scripts/tw-run`), set per area in the config. A command that could not exercise the code is reported as `not runnable`, not as a failure.
**Why.** A gate that fails because a toolchain is missing on the machine teaches agents to ignore gates.

## Requirements before the stack

**Decision.** `/teamwright:init` starts with the requirements document, not with a stack question. The owner's brief is the base, or an interview fills a fixed ten-section template (Jobs To Be Done, story map with MoSCoW, EARS requirements with a failing example, measurable non-functional requirements, constraints and install policy, glossary, integrations, technical decisions, assumptions). A fresh `requirements-reviewer` roasts each draft until it is ready, and the owner approves it; the stack, the deploy target and UI verification are derived from it. Spec tools then work per feature from the approved version.
**Why.** A stack chosen before the requirements decides them by accident, and a spec tool works one feature at a time — nobody checks the product as a whole. The author of a draft fills its gaps with what they meant; a reviewer that reads only what is written finds the requirement nobody can test and the flow that stops halfway, before they become code. The roast is economical by design: Medium and Low findings go as one batch, and a new round runs only when an accepted change alters what gets built.

## Acceptance is a record, not a sentence

**Decision.** The task-validator's acceptance verdict is a record, `docs/tasks/<ID>.validation/<n>.md`, with the commit it checked, written through the verify gate like a verify record. `DONE` needs the latest verdict `PASS` for the task's current code — also for a task with nothing to deploy.
**Why.** In the first full task cycle on a pilot, a task with nothing to deploy reached `DONE` with no acceptance at all, because "the orchestrator reads the verdict" was a rule no hook checked. A verdict line in free text could be stale after rework, revived by deleting a later `FAIL`, or missed for its formatting; a record with a commit and a ledger cannot.

## The gate runs once per state of the code

**Decision.** Roles run the full gate through `scripts/tw-gate <area>`, which keeps the whole output in a log and records the result for the content of the working tree (a git tree id, ignored files left out). The next run on the same content answers from a PASS record instead of running again; a FAIL, a run during which the tree changed, and `--fresh` always run. While working, the developer runs only the task's tests and the touched modules.
**Why.** In an autonomous run a small task took about 90 minutes, and its ten-minute gate ran five times on the same code: twice by the developer (who cut the output with `tail` and could not see the result), then by the flow, the reviewer and the validator. "Nobody's report is taken on trust" still holds: a cached PASS is the tool's record of a run on identical content, not an agent's sentence, and the reviewer and the validator still check `git status` and judge for themselves.

**Refined (0.11.0): the key is the area's files, the run outlives the call, the task's diff picks the gates.** A whole-tree key made a docs-only commit cost a 10–14-minute rerun (three times for one task in one project); the key is now the tree restricted to the area's scope — its dirs, dependency manifests, the config, the gate scripts and the files its commands name — which is what the gate can read; an area without dirs keeps the whole tree. Claude Code stops a Bash call at 10 minutes, and agents answered a cut gate by killing its container and starting over or by polling in sleep loops; the run is now detached in its own process group, a call waits ~9 minutes and otherwise exits 75 with a line that says to call again, and the same call attaches instead of starting another — a protocol an agent follows without a loop. Choosing the gates by the task's changed files (`--for-task`) stops a CI-only change from running a server suite; files no local gate checks (records, docs, CI configuration) choose none.

## Tests run through one wrapper, and a hook enforces it

**Decision.** Roles run tests only through `scripts/tw-test <area> [<tests>]`, gates through `scripts/tw-gate`, mutants through `scripts/tw-mutants`; the `test-guard` hook refuses test runners and gate scripts called directly and test output piped into `tail`/`grep`. tw-test runs the area's configured command (workers included), keeps the whole output in a log, prints a summary with the failed tests and their first error line, and answers a repeat — a failure too — from its cache. The guard has its own switch (`process.test_guard`, blocking by default) instead of following `mode`.
**Why.** In one project a test-writer ran the same 4-minute suite four times in a row — twice with the output cut, once with a flag that broke a fixture, once with the wrong worker count — while the role file already said not to. A rule an agent can skip under pressure is advice; one command that does the right thing, plus a refusal that names it, is a process. A cached FAIL is deliberate: rerunning unchanged code to see more of the output is exactly the waste. The guard does not follow `gate-first`, because a warning is what the role file already was.
