---
name: metrics
description: Weekly snapshot of agentic development metrics from git, the hook journal and Claude Code transcripts — throughput, cycle time (median, p75, n), review rounds, rework, fix and revert share, test functions per week, agent share with a broken-trailer warning, tokens and notional cost per task, and before/after windows around process events. Read-only; --write saves docs/metrics/metrics-<date>.md|json. Use when the owner asks how the agentic process performs, wants a baseline before a change, or a weekly snapshot.
argument-hint: "[--since YYYY-MM-DD] [--until YYYY-MM-DD] [--window-days N] [--event NAME=YYYY-MM-DD ...] [--format md|json] [--write] [--ci] [--compare snapshot.json] [--portfolio REPO ... [--anonymize]]"
allowed-tools: Bash(python3 scripts/metrics/tw-metrics *) Bash(python3 "${CLAUDE_PLUGIN_ROOT}/template/scripts/metrics/tw-metrics" *) Bash(git status *) Bash(git log *) Bash(test -f *)
---

# /teamwright:metrics — weekly snapshot

Arguments: `$ARGUMENTS`. Read-only: nothing is changed, committed or sent. `--write` adds one file under `docs/metrics/`; `--ci` asks an already authenticated `gh` for workflow runs and is skipped with a warning otherwise. **Every number comes from the script** — never from the session's memory, an agent's report or an estimate.

## 1. Run

The project's copy (installed with the kit) when `test -f scripts/metrics/tw-metrics` succeeds, else the plugin's — one of:

```bash
python3 scripts/metrics/tw-metrics $ARGUMENTS
python3 "${CLAUDE_PLUGIN_ROOT}/template/scripts/metrics/tw-metrics" $ARGUMENTS
```

A run from the plugin's copy outside a teamwright project works too: git and transcripts need no kit.

Add `--ci` yourself when the owner did not pass it and `gh auth status` succeeds and the repository has a GitHub remote: CI failure share and run times need it. Otherwise say in the report that CI numbers are `no data` and that `--ci` with a logged-in `gh` gives them.

Without `--format`, the output is Markdown. For your own reading of the numbers, run it once more with `--format json` (same data, every week, every task).

## 2. Report — in the owner's language (`language` in `.teamwright/config.yml`)

1. **Sources** — one line: which of git, hook journal, transcripts and CI were read. A source that is `no` makes its numbers `no data`; say that, never `0`.
2. **Summary** — the script's table as it is; add at most one sentence per row that needs it. Cost per task: always with its coverage and the reasons in the brackets. Many tasks "named by no session read" in a project with the autonomous chain → say that the runner's journal can be added (`docs/usage.md`, *Weekly snapshot*); do not download it unasked.
3. **Trend** — the last weeks from the weekly table: what moved (cycle time, rework, tests, cost) and over how many tasks (`n`). Under 10 tasks a median is an anecdote: say so. A cell `n=…, too few` has no median on purpose (`min_sample`); never compute one by hand.
4. **Events** — each before/after row with the script's wording: **correlation, not causation**. Never write "X made us N % faster".
5. **First release** — the script's section: days to the tag `release/first` (or "not released"), day 0, the bookkeeping share against its target with `profile: fast`, the slowest gate area, FR own / after release / inherited. With `--compare`: the side-by-side table as it is, labelled baseline / this; name the baseline only as the owner named it.
6. **Security checks** — the script's section, when present: findings per task, what the gate stopped, time to fix, exceptions. "never ran" is a gap to name, not a clean result; expired exceptions are the owner's to renew or drop.
7. **DORA keys** — the script's four rows as they are, `no data` with its reason included. The failure rate always with its sources in brackets; no comparison with industry levels.
8. **Incidents** — the script's section, when present. None recorded is "no data", not "no incidents".
9. **Limitations** — every warning, in the script's order. The agent-share warnings (`trailer-break`, `trailer-off`, `trailer-missing`) go first when present: the agent share is then a broken measurement, not less agent work.

With `--portfolio` the output is one table over several repositories: show it as it is, with its limitations, and skip the sections above. `[2 of 3]` in the total means the third has no such number; never fill it in. Different periods per row → propose `--since` and `--until`. The owner wants to publish it → `--anonymize`, and do not name the repositories in the text around the table either. Read only the repositories the owner named or listed in the config.

Task ids are hashed in the output; keep them that way in the report. Use `--raw-ids` only when the owner asks, and only for a local reading.

## 3. Baseline and weekly snapshots

Without a baseline "before", later numbers cannot be read. When the owner wants snapshots kept: `--write` once now (the git history gives the retrospective weeks), commit on "yes" (`docs(metrics): snapshot <date>`), and the same command weekly — teamwright has no scheduler of its own; a project scheduler or CI job can run `python3 scripts/metrics/tw-metrics --write` (`docs/usage.md`, *Metrics*). Transcripts are local and Claude Code removes old ones, so token numbers exist only for weeks a snapshot was taken while they were there.

Options (test patterns per stack, price table and its date, event paths, window) live in `.teamwright/tw-metrics.json`; the format is `scripts/metrics/tw-metrics.example.json`. `No test functions matched` → propose the `tests` entry for this stack, from the test files you see.
