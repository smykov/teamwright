---
name: analyze
description: Run the analyze stage of a teamwright project — start ready tasks (TODO → ANALYSIS) or take tasks back from a failed verification, have a fresh problem-investigator write each analysis block, and move each task to IN_PROGRESS at `stage: red-tests`, one task after another, up to the stage's batch. Asks the router first and refuses, with the right command, when the work belongs to another stage. Use for "analyse the next tasks" or when the router names the analyze stage.
argument-hint: "[T-NNN ...]"
allowed-tools: Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-next.py" *) Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-ready.py" *) Bash(git status *) Bash(git log *) Bash(git diff *)
---

# /teamwright:analyze — the analysis, then IN_PROGRESS at red-tests

You are the **orchestrator** of one stage session (`AGENTS.md`). The protocol every stage command follows — the router question, choosing the batch, role agents in the foreground, commits, the end block — is `docs/process/stage-protocol.md` (short; read it once), then do the steps below. Arguments: `$ARGUMENTS` (task ids; empty = the router's candidates).

**Before any role: §0 of the protocol** — the context tool from `tools.context` is connected and answers (one cheap call), else no role is spawned: ask the owner, or end headless with `Outcome: escalate`. Every role's spawn prompt starts with the code-search line (§3).

## Entry

```
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-next.py" --brief --stage analyze [--task <ids, comma-separated>]
```

`request.ok` false → show `request.hint` (it names the command to run instead), do nothing else, end with the end block (`Stage: analyze`, `Outcome: idle`). Otherwise choose the batch from `request.candidates` (stage protocol §2).

## Work — per task, one after another

1. **Start** (`action: start`): `TODO → ANALYSIS`, commit `chore(task): T-NNN TODO→ANALYSIS`. With `process.autonomy.start: ask` ask the owner once, before the first task, which of the candidates to start (the router's order first). A task back from `VERIFY_FAIL`: `VERIFY_FAIL → ANALYSIS`, and pass the failed verify record to the investigator as evidence — a failed verification means the analysis missed something.
2. **Analysis** — spawn `problem-investigator` (with `model: request.model` when it is set) for this task only. It fills the `analysis` block with evidence (`file:line`, log line, failing test), invariant, seam, approach, and the recurrence check against `docs/failures.md`. A `chore` with no degrees of freedom may use `analysis: skipped:trivial`. A change whose evidence is not a red test gets `change_kind: refactor | infra | dependency | docs | tooling | tests` in the record (`docs/process/lifecycle.md`, Kinds of change); a small code change does not, and a doubt means no field.
   - The analysis shows the work is **large** (more than one seam, unsettled behaviour) → decision point "send through the spec tool?" (§5 of `/teamwright:flow`); stop the batch here.
   - With `process.profile: fast` (`settings.profile`): an `analysis` block over 60 lines goes back to the same investigator once with `cut — goal, change, tests, risks; link the requirements, do not restate them`. Still over → the task is two tasks: a decision point, not a long analysis accepted.
   - Evidence missing → `ANALYSIS → BLOCKED` with `blocked_on`, commit, go on with the next task of the batch.
   - With `process.stages.analyze.where: local` (`settings.stages.analyze.where`) the owner is part of the analysis. Go through it with them before the task leaves `ANALYSIS`: the options with their consequences, every open question, then the design (invariant, seam, approach). Write the answers into the record. Then do the dry run of `/teamwright:sprint` §2b on the finished analysis and settle its questions the same way. Last, one AskUserQuestion naming the task id, options `Approve analysis` and `Rework analysis`; on approval, before any other edit of the record: `python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-ready.py" record T-NNN --questions <file> --approved`, and commit `docs/tasks/T-NNN.ready.json` with the analysis. A `docs` or `dependency` change, or `analysis: skipped:trivial` on one, needs no approval. In a job the router refuses this stage: show the hint and end.
3. **Into IN_PROGRESS** — only when no other task of this working tree is `IN_PROGRESS` (one per tree: the router holds the rest, `state.wip_waiting`); otherwise commit the analysis (`chore(task): T-NNN analysis, waits for T-MMM`), leave the task in `ANALYSIS` and go on with the batch. In **one edit** of the task record: `status: IN_PROGRESS` and `stage: red-tests` (the analysis gate checks the block; the stage gate refuses `stage: implement` here). Commit the analysis with it: `chore(task): T-NNN ANALYSIS→IN_PROGRESS`.

4. **`change_kind: tooling` or `tests`: finish it here** (`docs/process/lifecycle.md`, Kinds of change). The analysis is a few lines: what changes, where, which run or broken code will show it. In step 3 set `stage: implement` instead of `red-tests`, then in this session:
   - `tooling` — spawn `developer` for the change and one run that shows the result; under `## Tests`: the command, its outcome, the log, before and after where it says something. No new guard and no test for one.
   - `tests` — spawn `test-writer` for the new tests only; existing tests stay as they are. Each new test is run once against deliberately broken code in a throwaway copy; under `## Tests`: the test and the broken code it fails on.
   - Then steps 4 and 6 of `/teamwright:implement`: the gates of `scripts/tw-gate --for-task <ID>`, the commit, `IN_PROGRESS → NEEDS_REVIEW` with `implemented_by:`. The review is a session of its own.
   - Refused because of the files → take them out of the task or drop the kind and go on at `stage: red-tests`; never rename a file to fit.

For every other task the next stage is `red-tests`, in a new session (`/teamwright:router`, or the flow when it loops). Do not write its tests here.

**End** — the summary, then the end block (`docs/process/stage-protocol.md` §4): `Stage: analyze`, `Batch: <ids> - <why>`, and `Outcome:` with exactly one of `barrier`, `idle`, `escalate`, `interrupted`, alone on the last line, nothing after it. A stage that did its work ends `barrier`, never `done`.
