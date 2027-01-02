---
# Comments must be on their own lines: hooks read values literally, inline "# ..." would become part of the value.
id: T-NNN
title: <observable outcome in one line>
# type: feature | bug | rca | chore | incident  (rca = root-cause analysis; incident = broken in production now:
# /teamwright:incident adds detected_at, restored_at, severity, caused_by)
type: feature
# behaviour | refactor | infra | dependency | docs | tooling | tests: which evidence the task owes (lifecycle.md, Kinds of
# change). Empty = behaviour: a red test first, a review. The gates check it against the changed files.
change_kind: ""
# TODO → ANALYSIS → IN_PROGRESS → NEEDS_REVIEW → CODE_COMPLETE → DEPLOYED → VERIFIED → DONE
# side: BLOCKED | DEFERRED (+ absorbed_by: T-NNN, or dropped: decisions.md #N on the owner's decision) | VERIFY_FAIL (→ ANALYSIS)
status: TODO
# sub-stage inside IN_PROGRESS, written by the stage that finished its work: red-tests | implement
# (set to red-tests in the edit that moves the task into IN_PROGRESS - the stage gate requires it)
# (analyze sets red-tests, red-tests sets implement; review/verify set it when they send the task back)
stage: ""
# sprint the task was created in; never changes
sprint: <N>
# P0 prod down / data leak · P1 user-visible today · P2 hidden defect or proven-class debt · P3 cosmetic
priority: P2
depends_on: []
# false = no deployable artifact: CODE_COMPLETE → DONE directly
deploys: true
# what the running system exposes to verify: ui | api | both | none (checked by the verify gate)
# ui   = a UI record from the configured UI runner (tools.ui_verify in .teamwright/config.yml)
# api  = an API test record · both = one api AND one ui record
# none = pure internal / library / docs: with `deploys: false` no verify record is needed
# left empty, the task cannot reach VERIFIED or DONE: choose deliberately
surface: ""
# spec or plan this task implements (path + anchor, from the spec tool or docs/specs/); "" when there is none
# (naming its items, specs/001-login/tasks.md#T033, makes this record stand for them in the progress report)
design_ref: ""
# the spec tool's feature (its directory name), when design_ref does not point into it
feature: ""
# ONLY when the change cannot be checked by an api/ui test: why, in one line. Allows `kind: manual`
# verify records; reviewed like code, and a manual check must come from someone other than the implementer.
verify_exception: ""
# defect class, machine-readable (kebab-case, e.g. input-parsing, auth-session, retry-timeout).
# Same class on several tasks = recurrence candidates; metrics count tasks per class.
class: ""
# set by the reviewer when the same defect class was fixed before
recurrence_of: []
# optional, on a bug task: the task whose delivered work this defect escaped from. A person or an agent
# fills it in when the bug is found; metrics count escaped defects from it (metrics.md). Not checked by any gate.
escaped_from: ""
# true when the seam is a checker or guard - code whose whole guarantee is rejecting bad
# input (a validator, a manifest check, a permission guard). The test-writer's bite check
# is then a sweep of every condition, guard, return and write on the task's changed lines
# (test-writer, second spawn), not 2-3 wrong implementations.
checker: false
# true when the seam is critical code - its failure loses or corrupts data (sync, recovery
# after a restore, data deletion): a mutation sweep then covers the whole seam, not only
# the task's changed lines. Mutants live in docs/tasks/<ID>.mutants/ (scripts/tw-mutants).
critical: false
# rca task id, when this task is deferred into a root task
absorbed_by: ""
# soft hold reason; clear to "" when resolved
blocked_on: ""
# <workflow file>@<sha> of a CI run a headless stage did not wait for (docs/process/sessions.md §9); removed when it is read
ci_wait: ""
# REQUIRED before IN_PROGRESS, or `analysis: skipped:trivial` for a change with no design freedom.
# evidence: file:line, log line, failing test · invariant: what must stay true · seam: where the change goes
analysis:
  root_cause: ""
  evidence: ""
  invariant: ""
  seam: ""
  approach: ""
# type: rca replaces the block above with this one (required: root_cause, evidence, decision;
# no skipped:trivial). decision = the exit and what it changes: for (a) code, the invariant and
# the seam; for (b) architecture or (c) process, the owner's decision (docs/decisions.md row).
# invariant and seam stay useful for exit (a).
# analysis:
#   root_cause: ""
#   evidence: ""
#   decision: ""
#   invariant: ""
#   seam: ""
# agent or person who implemented the task; the reviewer must differ (checked by the review gate)
implemented_by: ""
# Review rounds are not a field: the gates count docs/tasks/<ID>.reviews/<n>.md files.
# After 2 rounds of REQUEST_CHANGES the next verdict is ESCALATE, not another send-back.
# Exit for a change with no design freedom, on the owner's answer "Skip review" (AskUserQuestion
# naming the task) or with a matching `change_kind: docs` | `dependency` (`tooling` where
# the project allows it); the review gate checks it:
#   review: skipped:trivial
# The line stays in the record and is visible at every later review of the history.
review: ""
# `ratified` = the owner accepts pushing this task's code although the task is not in an
# approved status (CODE_COMPLETE, DEPLOYED, VERIFIED, DONE). Any other value keeps pre-push blocking.
# An agent writes it only after the owner's answer "Push as is".
tail_code: ""
---

## Context

<Why this task exists. Links: FR-NN, OQ-NN, F-NNN, earlier tasks.>

## Acceptance

- [ ] <criterion, checkable>
- [ ] Failure branch: <input that reproduces the defect / edge case> → <expected>, verified by <data / log>
- [ ] Test that fails without the change: `<test name>`

## Autonomy

<What the stages may decide here themselves, or must not, beyond docs/process/handoff.md.>

## Tests

<test-writer: guarantee → test; bite check — each deliberately wrong implementation and the test that caught it.
Second spawn, before review: ### Failure branches — guarantee → test → mutation (file::symbol, change) → killed.
Mutations of existing code are kept as entries in docs/tasks/<ID>.mutants/; name the catalog and the tw-mutants summary here.>

## Investigation

<problem-investigator: evidence and reasoning behind the analysis block.>

## Review

<One line per round: `Round N — <verdict> — reviews/<N>.md`. Full records: `docs/tasks/<ID>.reviews/<N>.md`.>

## Verification

<One line per round: `Round N — <kind> — <PASS|FAIL> — verify/<N>.md`. Full records (append-only):
`docs/tasks/<ID>.verify/<N>.md`, template `docs/tasks/_verify-template.md`.>

## Validation

<One line per round: `Round N — <PASS|FAIL|NEEDS_OWNER> — validation/<N>.md`. Full records (append-only, written by
task-validator): `docs/tasks/<ID>.validation/<N>.md`, template `docs/tasks/_validation-template.md`.>

## Rollback

<Only when `scripts/tw-gate --risky <ID>` lists a migration, an API contract or production config: how to back out, behind which flag, whether data the new version writes survives a rollback.>
Compatible: <yes | no> — <does the running version keep working against the change: expand → migrate → contract, no removed or renamed field>

## Notes

<Decisions made during work, review findings, what it turned out to be.>
