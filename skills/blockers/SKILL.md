---
name: blockers
description: What the team is waiting on a person for — open questions, escalated reviews, acceptance that needs the owner, BLOCKED and held tasks, stale blocked_on, uncommitted or unpushed work — each with its class (credentials, infrastructure, external, device, decision) and the tasks it unblocks, highest impact first. Then, on request, walks the owner through the open questions and decisions one at a time and records each answer (decisions.md, open-questions.md, blocked_on, BLOCKED → TODO), so the flow can pick the tasks up again. Use when the owner asks what is stuck, what is blocked, what needs their decision or answer.
argument-hint: "[--answer] [OQ-NN | T-NNN ...]"
allowed-tools: Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-blockers.py" *) Bash(python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-next.py" *) Bash(git status *) Bash(git log *) Bash(git diff *) Bash(scripts/tw-req *)
---

# /teamwright:blockers — what waits for you, and your answers

Arguments: `$ARGUMENTS`. Without `--answer` the command is read-only: the list, then one question — answer now? `--answer` goes straight to answering; ids narrow it to those items.

Talk to the owner in the language of `language` in `.teamwright/config.yml` (or the language they write in). Every item and number comes from the script — never from the session's memory.

## 1. Data

```bash
python3 "${CLAUDE_PLUGIN_ROOT}/scripts/tw-blockers.py" --json
```

- `installed: false` → suggest `/teamwright:adopt` or `/teamwright:init` and stop.
- `items` — already ordered by impact (highest priority they unblock, then how many tasks). Each: `kind` (question, escalated, acceptance, blocked, held, tree), `id`, `cls` (credentials, infrastructure, external, device, decision, other), `need`, `tasks` (held directly), `unblocks` (those plus everything depending on them), `top_priority`, `evidence` (records to read), and for a question `options`, `asked`, `mentioned_by`, `in_table`.
- `kind` is also `stopped`, `failed`, `stalled` or `merge`: the autonomous queue on GitHub — an Issue's chain stopped for the owner, a stage failed, a chain died with no run alive, a pull request from `task/T-NNN` waits. `github.checked: false` with `applicable: true` → say "GitHub not checked" and the reason: never report the queue as clear.
- `handoff` on an item: a stage stopped and left the question, the options and what it knows in the record's `## Handoff`; read that entry, not the code again. `not-ready`: the Issue has the label, but the record is not enough to finish the task, so no stage starts: `/teamwright:sprint` §2b prepares it.
- `open-pr`: the chain finished, but its branch is not merged and no pull request is open: the owner opens it from the branch in `need` and merges it. `postponed: true` on a blocked or held item: a recorded decision already put it off; list it last, in one line, and ask nothing about it.
- `stale` — `blocked_on` names a question that is already answered: the task waits for nothing but a field edit.
- `stuck_tasks` of `open_tasks`, `by_class`, `paused`.

## 2. The list

1. **One line** — "N items hold M of K open tasks" (+ "team paused" when `paused`).
2. **Decisions and questions** (`cls: decision`) — table "Item | What is needed | Unblocks | Asked". For a question, the question and its options; for `escalated`, read the review record in `evidence` and say in one sentence what the reviewer asks the owner to decide; for `acceptance`, the validator's ask from its record.
3. **Actions outside the repository** — `credentials`, `infrastructure`, `external`, `device`, `other`, grouped by class: what to do by hand and where (a key in the provider's console, a DNS record, a check on a real phone). The team cannot do these; after the owner does one, the next `/teamwright:flow` continues the task (for `acceptance`: a new validation round).
- `follow-up`: findings at Medium or higher with no decision; the owner decides in `/teamwright:sprint` §1b. `refused`: a stage ended `escalate` again and again for one task with no commit on it, so the router no longer starts it; read the last refusal (the session log or the Issue's run report), fix the cause, and a commit on the task lets it run again. `degraded`: the latest review or acceptance of an open task ran without the context tool; name it before a merge, re-run or accept. Accepted by the owner → a row in `docs/decisions.md` whose Question names that record (`T-5.reviews/2 ran without the context tool`): the item goes away until a newer record of the task has the same gap.
4. **Autonomous queue** — `stopped`, `failed`, `stalled`, `merge`, `open-pr`: what happened, the link, and the one step that moves it: merge the pull request, or restart the Issue's chain after fixing the cause — remove `tw:stop` / `tw:failed` and the `teamwright` label, then set `teamwright` again (only a fresh `labeled` event starts the dispatcher). Say it in these words: the steps live in the workflow, not in the repository. A `merge` item with `no_checks`: the pull request was opened by `github-actions`, so its own `pull_request` run waits in `action_required`; the check that counts is the CI run the chain dispatched on `task/T-NNN`.
5. **Clean-up** — `stale` items (clear `blocked_on`), a question `mentioned_by` tasks whose `blocked_on` is empty (does the task wait for it? — the router's warning), a question missing from `docs/open-questions.md` (`in_table: false`: add the row), `tree` items.

Nothing waits → say so in one line and stop. Then ask once (AskUserQuestion): **answer the open questions and decisions now?** — "yes, in order of impact" (recommended) / "only some" / "not now".

## 3. Answering (`--answer`, or "yes")

Only items the owner can settle here: `question`, `escalated`, `acceptance` whose ask is a decision, `blocked` / `held` whose reason is a decision, and `stale`. One item at a time, in the list's order (or the ids given).

For each:

1. **Context first** — read what the item points to: the question's row, the tasks it holds (`Context`, `Acceptance`, `analysis`), the spec sections and requirements they name (`scripts/tw-req <ID>`), the review or validation record. One short paragraph: what is asked, why it matters now, what it unblocks.
2. **Ask** — AskUserQuestion with the row's options (or options drawn from the records when the row has none), the recommended one first with its consequence in one line; the owner can always write their own answer. Add "drop the question" when the records show it may no longer matter, and "skip for now". Never answer for the owner, and never pick a default because the owner is away.
3. **Record the answer** (Edit, never the shell):
   - `docs/decisions.md` — a new row at the end of the table (append-only): date, task, the question (`OQ-NN: …`), `Was` = the options offered, **the decision**, why in the owner's words, `Proposed by` (agent / owner), `Decided by: owner`.
   - `docs/open-questions.md` — the row's Status: `answered → decisions.md #N` or `dropped (why)`.
   - Every task whose `blocked_on` now names only resolved questions → `blocked_on: ""`; free-text `blocked_on` the answer settles → `""`.
   - A `BLOCKED` task the answer settles → `BLOCKED → TODO` (lifecycle: "decision made"); it keeps its analysis. A task the answer changes (scope, acceptance) — update its `Acceptance` / `Context` in the same edit, and say what changed.
   - `handoff` → the owner's answer in one line after `Answer:` of the last `## Handoff` entry, and in `Acceptance` / `Context` when it changes them; the router then offers the task again and the next session starts from that entry.
   - `escalated` → the owner's decision, *fix* and *cut scope* too, goes into `docs/decisions.md`: the task id in `Task`, the record in `Question` (`T-5.reviews/3 escalated: …`), `owner` in `Decided by`. Without that row, newer than the record, the router offers no next review. Then the task follows it: `BLOCKED → TODO` with the decision in its `Context`, or `DEFERRED` / a new task when the owner says so. The review records stay as they are. A record with `**Owner choice**` offers three answers; ask them as written, the recommended first:
     - *fix* — `BLOCKED → IN_PROGRESS` at `stage: implement`, the record's blocking findings as the brief; the decision starts a new count of send-backs.
     - *cut scope* — the owner names the Acceptance line(s) that leave the task; each becomes a new task or a follow-up line marked `[post-release]`; the task's Acceptance is narrowed in the same commit, then `BLOCKED → NEEDS_REVIEW` (or `IN_PROGRESS` at `stage: implement` when the rest still needs work).
     - *ship as is* — the finding is the owner's accepted risk: a row in `docs/decisions.md` naming it, the finding as a follow-up line (marked `[post-release]` with `profile: fast`), `BLOCKED → NEEDS_REVIEW` with the decision in `Context`; the next reviewer keeps the finding's row with `accepted: decisions.md #<n>` in its Required change cell, and the review gate then does not count it (only when row n is the owner's for this task and the owner answered *Ship as is* to an AskUserQuestion that names the task id: ask it that way, with the labels `Fix`, `Cut scope`, `Ship as is`; a plain message is not recorded). A Critical finding or one of an always-blocking category (security, secret leak, weakened test) is never shipped as is: the gate still counts it.
   - `acceptance` (NEEDS_OWNER) → write what the owner did or decided into the task's `## Validation` notes; the next flow spawns `task-validator` for a new round.
   - `skip` → nothing changes; `stale` → only the field edit.
4. Next item. After each answer say in one line what it unblocked.

At the end: one list of every file changed, then **commit once on "yes"**, staged by path — `docs: answers to OQ-01, OQ-03` for the documents, plus one `chore(task): T-NNN BLOCKED→TODO` line per status change in the body (the commit-msg convention). Push only on the owner's "yes": ask once, and where the project runs the autonomous queue recommend it, because the queue works from the remote's default branch and does not see an answer that was not pushed. Then run `tw-next.py --json` and say what `/teamwright:flow` will do next.

## 4. Merging (`merge` items, only on the owner's "yes")

One pull request at a time, in the list's order; never merge one the owner has not named or approved.

1. **Check** — `gh pr view <n> --json mergeable,statusCheckRollup,files,body` and the diff: what changed against the task's `Acceptance`, which checks are red or pending, whether the branch conflicts. Red, pending or conflicting → say so and do not merge unless the owner answers "merge anyway" to that fact.
2. **Ask** — one paragraph: what the task did, the checks, what stays open (follow-ups, `Validation` waiting for a device). "Merge?" with the recommendation first.
3. **Merge** on "yes" — `gh pr merge <n> --squash --delete-branch`, then pull the default branch. The Issue closes through `Closes #N` in the pull request; if it stays open, close it with a link to the pull request.
4. **Bring the records up to date** (Edit, never the shell): the status in `docs/tasks/T-NNN.md` only as the lifecycle allows (a task waiting for deployment or verification stays where it is, and the list says what it waits for), the follow-ups it filed, and `DONE` tasks in the sprint's plan when the project keeps one. Commit once on "yes", staged by path.
5. **Push** the merge's pull and the records commit on the same "yes" to the merge, and check that the local default branch is level with the remote: the autonomous queue works from the remote and does not see local commits.
6. Say what the merge freed: tasks with `depends_on` on it, and the queue, which continues by itself where the project runs the dispatcher on merges.

## Rules

- Read-only until the owner says "yes" to answering; nothing is recorded without their answer.
- Status changes only `BLOCKED → TODO` here; everything else is the flow's.
- An answer that contradicts `docs/requirements.md` or an earlier decision → say which, and ask whether it replaces it (then the new row's `Was` references the old #; old rows are never edited) — never record two decisions that disagree.
- Questions that arise while answering are new `OQ-NN` rows at the end of the table, not inline notes.
