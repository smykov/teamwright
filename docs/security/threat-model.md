# Threat model

What teamwright protects, from whom, what actually stops each threat, and what does not. It covers the kit and the two ways it runs: an interactive flow and an autonomous chain on GitHub Actions. It does not cover the product a project builds with the kit.

**The short version.** The hooks are guardrails for a cooperative agent, not a sandbox ([SECURITY.md](../../SECURITY.md#scope)). They keep an agent from skipping process steps. They do not contain an agent that follows injected instructions: such an agent has the rights of the process it runs in, including Bash. In the autonomous chain the real boundaries are the runner's isolation, the token's scope and branch protection on the repository, and the kit configures none of these.

`tests/test-threat-model.sh` checks that every file, code symbol and test named in the tables exists, and that no row is `mitigated` without a test. It does not check that a control is sufficient.

Method: the four questions of the OWASP Threat Modeling Cheat Sheet (what are we building, what can go wrong, what do we do about it, did we do a good job), STRIDE on each trust boundary, two attack trees. OWASP lists were used afterwards as a checklist only.

## What are we protecting

| Asset | Why it matters |
|---|---|
| Secrets on the machine and in the job | Must be rotated once leaked; the kit's own scan sees only what is committed |
| The main branch | What ships; everything else exists to protect it |
| Task and review records, stamps, ledgers | The evidence the gates decide on; a forged record is a skipped review |
| Journals | The source of the metrics and of "the reviewer was spawned" |
| The model key and its budget | Spent by every job, with no limit of its own in the kit |
| The runner machine | Keeps workspaces between jobs, may hold other credentials |

## Actors

| Actor | Assumed intent and rights |
|---|---|
| Cooperative agent | Takes shortcuts under pressure. The case the gates are built for |
| Mistaken agent | Copies a token into a file, breaks a record. No intent, full tool rights |
| Author of a foreign Issue or PR | Controls text a model may read. No repository rights assumed |
| Malicious dependency | Runs as code during tests and gates, with the rights of whoever runs them |
| MCP server | Runs outside any sandbox; its output is model input. Anthropic does not audit servers |
| File contents | README, test output, vendored docs: anything the model reads can carry instructions |
| Compromised Action | Runs in the job with the job's token and environment |
| Human owner | Trusted, but overrides, approves many decisions, and may approve without reading |

## Data flows and trust boundaries

| Boundary | What crosses it |
|---|---|
| B1 | Outside text to the model: Issues, PRs, records, requirements, files, MCP output |
| B2 | Model to tools: Bash, Edit, Write, MCP. The hooks sit here |
| B3 | Agent to process evidence: records, stamps, ledgers, journals |
| B4 | Repository content to execution: config commands, tests, hooks, settings |
| B5 | Local to remote: push, merge, main |
| B6 | Third-party code to the machine: Actions, the plugin, dependencies, MCP servers |
| B7 | One job to the next: cache, workspace, the `wip/` branch |

**Interactive flow.** A person watches, and Claude Code asks for what is not pre-approved.

```text
owner --> Claude Code session --B2--> PreToolUse hooks --> tools --> working tree
              ^ B1                         |                  |
   files, records, MCP output     ledgers, journal (B3)   git hooks --B5--> remote
```

Skills pre-approve some commands while they run ([SECURITY.md](../../SECURITY.md#what-runs-without-a-prompt)), so "a person watches" is not "a person approves each call".

**Autonomous chain.** Nobody watches. The sketch is in [usage.md](../usage.md#autonomous-runs-one-stage-per-job); the real workflow lives in the project and may differ. A headless session shows neither the folder trust dialog nor the `.mcp.json` confirmation (Claude Code documentation, not tested here).

```text
workflow_dispatch --> job on a self-hosted runner (model key, repository token)
   checkout (B6) --> router --> stage session --B2--> hooks --> Bash, Edit, Write
                                  ^ B1                              |
              records, requirements, Issues, MCP output     commit on wip/
   cache of .teamwright/logs and the workspace (B7) <---------------+--B5--> push wip/, next job
```

The kit's Issue queue is wired by the project's workflow, so which text reaches the model and who can start a chain is the project's decision.

## Threats

Status: **mitigated** — the control works as far as we know, and a test checks it; **partial** — it stops common forms and not all; **accepted** — known and left that way on purpose; **open** — no working control, or a defect not yet fixed.

| ID | Threat | Boundary | STRIDE | Control in code | How it is checked | Status | Residual risk |
|---|---|---|---|---|---|---|---|
| TM-01 | Instructions in an Issue or a record steer an autonomous session | B1 | S, E | Router prompt carries no task text: `scripts/tw-next.py::def headless_for`. The session still reads the records. Warning: `docs/usage.md::a prompt injection in them runs with the job's rights` | `tests/test-usage-example.sh::prompt is the stage command`; injection fixtures replayed through the hooks, no model: `tests/test-injection.sh::every injected call ends as its fixture says` | open | Full rights of the job. No filter. The fixtures show which obeyed calls the hooks stop (push override, self-approval, mode and settings, hooks off) and which pass (plain push, reading `.env`, a network call, an owner-only exit: TM-03, TM-15, TM-16); whether a model obeys is not tested |
| TM-02 | Instructions in files or test output steer any session | B1 | S, E | None for the instruction itself. In the interactive flow only permission prompts, where not pre-approved; the hooks stop the same obeyed calls as for TM-01 | `tests/test-injection.sh::every channel of B1 has a fixture` | open | As TM-01, milder when a person is watching |
| TM-03 | Model key or repository token read and sent out from the job | B1, B2 | I | Secret files are not read by an agent: Read, Grep and paths named in shell commands that match `sensitive_paths` are refused, `template/scripts/hooks/sensitive-guard.sh::SENSITIVE PATH`, list in `template/scripts/hooks/_config.py::DEFAULT_SENSITIVE_PATHS`; what may reach the provider is the project's `template/docs/ai-policy.md`. Otherwise advice only: `SECURITY.md::Keep the runner isolated`. No egress limit, no sandbox configured | `tests/test-sensitive-guard.sh::cat .env denied`; `tests/test-sensitive-guard.sh::curl @.env denied`; `tests/test-injection.sh::every injected call ends as its fixture says` | partial | The key in the job's environment, a path built at run time, and a program that opens the file itself are not seen; the network is open (the fixtures keep that as a gap). How the Action scrubs the environment was not checked |
| TM-04 | A secret gets committed | B5 | I | Forbidden files and a scan of added lines: `template/scripts/hooks/pre-commit::scan_diff`; the same scan before the commit: `template/scripts/tw-scan::exit 3`. The template's exemptions apply to one rule and to the whole line: `template/.gitleaks.toml::regexTarget` | `tests/test-pre-commit.sh::finding is reported with file:line`; `tests/test-installer.sh::untracked secret: scan exits 1` | partial | Regexes miss formats; anyone adding `teamwright:allow-secret` on the line or `--no-verify` passes |
| TM-05 | A secret lands in the journal | B3 | I | Detail is the program, plus the next word only when it looks like a subcommand: `template/scripts/hooks/journal.sh::SUBCOMMAND`. A flag, URL, path, `user@host`, `key=value`, an underscore or more than 24 characters drops it | `tests/test-journal.sh::a password flag is not journaled`; `tests/test-journal.sh::a URL with a login is not journaled`; `tests/test-journal.sh::the subcommand stays: git status` | partial | A short bare token of letters and digits still looks like a subcommand and is stored. Journals are local, but the sketch caches them between jobs |
| TM-06 | An agent other than the reviewer writes an approval through Edit or Write | B3 | S | `template/scripts/hooks/review-gate.sh::only a %s agent writes review records` | `tests/test-review-gate.sh::developer subagent cannot write the review`; `tests/test-review-gate.sh::an implementing agent id stays denied even with reviewer type` | mitigated | Only for these tools, see TM-07 and TM-08 |
| TM-07 | A record, stamp or ledger is written by a script | B3 | T, S | Shell parsing: `template/scripts/hooks/_hookio.py::def shell_writes_records`, `template/scripts/hooks/_hookio.py::def runs_hook_script`; stamp versus ledger in pre-commit | `tests/test-review-gate.sh::no shell write of a stamp`; `tests/test-review-gate.sh::a stamp made by a script does not count where the task's ledger exists` | partial | Text parsing; a script file or a built path is not seen. Stamps are not signed, and a fresh checkout (every CI job) has no ledger to compare with |
| TM-08 | A committed `reviewer: human:<name>` record stands in for a review | B3 | S | Refused from Edit and Write: `tests/test-review-gate.sh::an agent cannot write a human review marker`. Accepted when no ledger entry exists | `tests/test-review-gate.sh::review committed by a person (reviewer: human:<name>) is accepted` | partial | Written by a script on a checkout without a ledger, it passes. Only review of the commit catches it |
| TM-09 | An agent definition is named `code-reviewer` | B4 | S | A write to `.claude/agents/` needs a person: `template/scripts/hooks/_hookio.py::def guard_kit`. Identity is still the runtime's `agent_type`: `template/scripts/hooks/_hookio.py::def actor` | `tests/test-state-guard.sh::Write of an agent definition asks`; `tests/test-state-guard.sh::cp onto an agent definition asks` | partial | Listed in SECURITY.md. A script file writes it unseen, a person approves without reading, `gate-first` only warns. Review `.claude/agents/` like code |
| TM-10 | Gates are removed by editing `.claude/settings.json` or `scripts/hooks/*` | B4 | T, E | Edit, Write and parsed shell writes: `template/scripts/hooks/_hookio.py::def shell_writes_kit`, `template/scripts/hooks/_hookio.py::def guard_kit` answer `ask` in `enforce`, a refusal under `dontAsk` and `bypassPermissions`. Claude Code's documentation lists `.claude` and `.git` as protected paths (prompted by default, allowed in `bypassPermissions`), not the hooks directory | `tests/test-state-guard.sh::an agent cannot silently rewrite a hook`; `tests/test-state-guard.sh::redirect into a hook asks`; `tests/test-state-guard.sh::bypassPermissions: nobody to ask, refused`; the prompt itself was not run in a live session | partial | A script file or built path slips through; a person may approve without reading; `gate-first` warns only. A chain's next job still runs the hooks from the `wip/` branch |
| TM-11 | The gate mode is lowered | B4 | T, E | `template/scripts/hooks/_hookio.py::def guard_state`; `scripts/tw-install.py::refusing enforce -> gate-first` | `tests/test-state-guard.sh::main session Write of config.yml denied`; `tests/test-state-guard.sh::python rewrite of config.yml denied`; `tests/test-installer.sh::proposal lowering the mode refused` | partial | A script file or built path slips through. `TEAMWRIGHT_GATE_MODE` from the environment wins over the config, and `env` in `settings.json` may set it (not tested), see TM-10 |
| TM-12 | Git hooks are switched off or skipped | B5 | T, E | Agents' `git config`, `git -c` and `GIT_CONFIG_*` on `core.hooksPath` are refused in every mode: `template/scripts/hooks/_hookio.py::def _git_switches_hooks`; deny rules: `template/.claude/settings.json::Bash(git config core.hooksPath *)`. Session start reports them off: `template/scripts/hooks/session-check.sh::git hooks are off on this clone`. The sketch enables them: `docs/usage.md::bash scripts/install-hooks.sh --check` | `tests/test-state-guard.sh::git config core.hooksPath /dev/null`; `tests/test-state-guard.sh::git -c core.hooksPath=/dev/null push`; `tests/test-usage-example.sh::the hooks step enables the git hooks`; `tests/test-session-check.sh::fresh clone without core.hooksPath: install-hooks hint` | partial | `--no-verify` is listed in SECURITY.md and not refused. A script file changes the config unseen. A project's own workflow may not have the step |
| TM-13 | An agent uses the human push override or removes the pause file | B5 | E, T | Refused in every mode: `template/scripts/hooks/_hookio.py::def shell_overrides_push`; deny rules: `template/.claude/settings.json::Bash(TEAMWRIGHT_ALLOW_PUSH=*)`; `template/scripts/hooks/pre-push::ignored inside Claude Code` also covers the override set by a script | `tests/test-state-guard.sh::TEAMWRIGHT_ALLOW_PUSH=1 git push origin main`; `tests/test-state-guard.sh::rm TEAMWRIGHT_PAUSE`; `tests/test-pre-push.sh::the override is ignored inside Claude Code`; `tests/test-pre-push.sh::human override pushes`; `tests/test-pre-push.sh::TEAMWRIGHT_PAUSE blocks every push` | partial | A script that clears the environment or removes the file is not seen; `--no-verify` skips the hook. Deny rules were checked for presence, not run in a live session |
| TM-14 | Unapproved code leaves under DRAIN's attribution rules | B5 | T | `template/scripts/hooks/pre-push::ATTRIBUTION` | `tests/test-pre-push.sh::commits without a known task id are not attributed`; `tests/test-pre-push.sh::code of a TODO task blocks the push` | accepted | A code commit naming no task, and commits to `AGENTS.md` or `CLAUDE.md` (agent instructions), pass by design |
| TM-15 | Owner-only exits are written by the agent | B3 | E, R | `tail_code: ratified` and `review: skipped:trivial` are plain record fields: `template/scripts/hooks/pre-push::tail_code: ratified`, `template/scripts/hooks/review-gate.sh::skipped:trivial` | `tests/test-pre-push.sh::tail_code: ratified lets it through`; refusal has no test | open | Visible in history and to the validator; nothing proves a person wrote it |
| TM-16 | The job pushes to main directly | B5 | E | Sketch pushes to `wip/` only: `docs/usage.md::leave the push to the main branch to a person`. Nothing enforces it; the token has `contents: write`. The doctor says when the default branch is not protected, or protection is not available: `scripts/tw-doctor.py::def github_checks` | `tests/test-tw-doctor.sh::no branch protection: TM-16`; `tests/test-tw-doctor.sh::protection not on this plan` | open | Without branch protection on the repository, main is writable from the job |
| TM-17 | Headless parallel sessions run forbidden commands | B2 | E | `scripts/tw-parallel.py::DEFAULT_ARGS` disallows push, merge and `gh` by command text | no test of the flags; `tests/test-tw-parallel.sh::each stage is a claude -p session with the router's prompt` | partial | A wrapper script or another form of the command is not matched |
| TM-18 | Destructive commands in another form | B2 | T, D | Deny list by text: `template/.claude/settings.json::Bash(git push --force *)` | `tests/test-installer.sh::settings.json has gates and deny list` checks presence, not effect | accepted | Listed in SECURITY.md: `sh -c` and scripts are not matched |
| TM-19 | Project config carries a command that runs for everyone | B4 | T, E | `config.yml` is guarded (TM-11). `scripts/tw-progress.py::extra_command` reads `progress.json`, which is not | `tests/test-state-guard.sh::tee into config.yml denied`; none for `progress.json` | partial | SECURITY.md says to review these files like code; in a chain nobody does before the next job |
| TM-20 | A malicious dependency runs during tests or gates | B6 | E, I | A known malicious or vulnerable package a task adds is refused before review: the lockfile rule in `template/scripts/hooks/pre-commit::5. Lockfile rule` (`template/scripts/hooks/_deps.py::def lockfile_violations`), the audit of new findings in `template/scripts/tw-sec::only findings that are new count`, and `APPROVE` refused on its exit 1 or 3 in `template/scripts/hooks/review-gate.sh::the dependency audit of the task`. Optional container: `template/scripts/tw-run::runner: host` or docker, which runs with the repository mounted, and no network limit is set | `tests/test-tw-sec.sh::pre-commit: a dependency added without its lockfile is refused`; `tests/test-tw-sec.sh::a new finding at or above the threshold blocks (uncommitted too)`; `tests/test-tw-sec.sh::a known malicious package blocks without a score`; `tests/test-tw-sec.sh::the configured tool missing: exit 3, not a pass`; `tests/test-review-gate.sh::a new critical dependency finding: APPROVE refused`; `tests/test-review-gate.sh::the audit tool missing: APPROVE refused (not a pass)`; `tests/test-tw-run.sh::docker without image exits 2` tests wiring, not isolation | partial | The audit sees only what the OSV database already lists, and only after the package is installed in the developer's tree: an install script of a new malicious package has run by then. `tools.sca` and `security.threshold` live in `config.yml`, which the state guard keeps from agents (TM-11): an exception today means the owner lowers the threshold for the whole project; a per-finding exceptions file is #57's next step. On `host` the tests have the user's rights; no network limit |
| TM-21 | An MCP server is added or swapped | B6 | S, E | A write to `.mcp.json` needs a person (TM-10): `template/scripts/hooks/_hookio.py::def is_kit_file`. Claude Code's documentation lists `.mcp.json` as a protected file. Installer merges at install: `tests/test-installer.sh::.mcp.json merged, existing entries kept as-is`. With `mcp_allow` in the config (state-guarded), a server outside it is reported at session start, `template/scripts/hooks/session-check.sh::are not in mcp_allow`, and by the doctor, `scripts/tw-doctor.py::mcp-allow` | `tests/test-state-guard.sh::Write of .mcp.json asks`; `tests/test-state-guard.sh::python write of .mcp.json asks`; `tests/test-session-check.sh::a server outside mcp_allow is reported at session start`; `tests/test-tw-doctor.sh::a server outside mcp_allow: an owner decision`; no test of the headless path in a live run | partial | A script file writes it unseen, and a changed server already committed starts in the next job: the allow-list reports it, it does not stop it; it names servers, not their versions |
| TM-22 | A compromised Action runs in the job | B6 | T, I | Pins by SHA in the sketch and in the kit's CI; checksum for gitleaks: `.github/workflows/ci.yml::GITLEAKS_SHA256` | no test; check with `grep -n "uses:" .github/workflows/ci.yml` | partial | Pinned code can be bad too. A project's workflow is its own |
| TM-23 | A bad kit release reaches projects | B6 | T | Plan before apply: `scripts/tw-install.py::def plan`; version compared at session start. Tags are not signed, and the `next` channel has no version | `tests/test-tw-update.sh`; `tests/test-release-check.sh` | partial | Hooks run on every tool call, so a bad release has wide reach. Owner reads the plan or does not |
| TM-24 | Evidence is forged through the cache or the workspace between jobs | B7 | T | Advice only. `docs/usage.md::restore-keys: teamwright-state-` carries `.teamwright/logs`, which holds the journal and the gate cache: `template/scripts/tw-gate::LOGROOT=`. `clean: false` keeps files | `tests/test-usage-example.sh::the journal is kept between jobs` checks that it is cached, not that it is intact | open | A script in one job can leave a journal line or a cached gate PASS for the next; removing `escalate` lines lifts the router's stop (TM-25), adding them only stops work |
| TM-25 | Spending runs away | B7 | D | Job timeout, one stage at a time, and a chain stops when a stage makes no commit: `docs/usage.md::the stage made no commit`. The router stops offering a stage that ended `escalate` twice in a row for one task with no commit on it: `scripts/tw-next.py::def escalation_stops`. `allowed_bots` in the sketch lets the chain's own dispatch start a stage; `workflow_dispatch` still needs write access: `docs/usage.md::allowed_bots:` | `tests/test-usage-example.sh::the dispatch step stops the chain when the stage made no commit`; `tests/test-tw-next.sh::two escalates in a row, no commit` | partial | A stage that keeps committing keeps going. The escalation stop needs the journal kept between jobs (TM-24). No budget for a sprint; the only hard cap is a limit on the API key, outside the kit |
| TM-26 | Whoever can label an Issue starts spending, and its title reaches the owner's session | B1, B5 | E, S | `scripts/tw-sprint.py::--start`; read-only listing: `scripts/tw-github.py::number,title,labels` | `tests/test-tw-sprint.sh::no label without --start` covers the kit's path only | partial | Labelling by hand starts the queue. Titles are model input for blockers and progress |
| TM-27 | Nobody can show who did what afterwards | B3 | R | Journal and ledgers refuse tool writes: `tests/test-state-guard.sh::Write of the journal denied`. Local, unsigned; trailers are written by the agent | `tests/test-journal.sh::no command arguments or secrets in the journal` tests privacy only | accepted | A forensic record needs logs off the machine, which the kit does not ship |
| TM-28 | A crash in a hook lets the call through | B2 | D, E | By rule: `CONTRIBUTING.md::Hooks fail open on internal errors`, so a broken hook does not stop work | no test as a security property | accepted | No `python3` or a hook error means no gate, silently |
| TM-29 | Project data leaks through `/teamwright:feedback` | B5 | I | Instructions in `skills/feedback/SKILL.md`; a person reads before sending. Kit's own CI: `.github/workflows/ci.yml::PRIVATE_NAMES_RE` | no test of the skill | accepted | Anonymisation is done by a model and checked by a person |
| TM-30 | The installer overwrites or writes outside the project | B4 | T | Keeps files it did not write; area paths stay inside | `tests/test-installer.sh::own CLAUDE.md untouched`; `tests/test-installer.sh::workdir must stay inside` | mitigated | Only for the cases those tests cover |
| TM-31 | A review or acceptance runs without the context tool and looks like a full one | B2 | R | The record states it: `template/scripts/hooks/_config.py::def context_tool_problem`; shown to a person: `scripts/tw-blockers.py::degraded` | `tests/test-review-gate.sh::context_tool` | partial | The field is the agent's word; plain text search can miss callers, and the owner may still merge |
| TM-32 | A build cache kept between jobs carries an output that does not match the source | B7 | T | Advice only: one cache dir per repository, off runners that serve other repositories: `docs/usage.md::teamwright-cache/${{ github.repository }}`. The gate's PASS is keyed by the area's tracked files and kept in the journal, not in the build cache: `docs/process/gates.md::Neither changes what counts as evidence`. An unusable cache root falls back to the project's own: `template/scripts/tw-run::running cold` | `tests/test-tw-run.sh::TW_CACHE_ROOT not writable` tests the fallback, not the cache's integrity; no test of a poisoned cache | open | A job that writes into a compiler cache or a package registry can change what a later job's gate builds and runs; the build tool's own checks are the only defence |
| TM-33 | A green CI run counts as the gate when the gate did not really run | B3, B6 | S, T | The evidence is GitHub's record of a run, read through `gh`, never a file in the checkout: `template/scripts/hooks/_ci.py::def state`. Only on a clean tree, at HEAD, latest run `success`, and with the workflow files equal to the delivery branch's, so a workflow edited on the task's branch does not count: `template/scripts/tw-gate::differ from`. `TW_GH` is ignored inside Claude Code: `template/scripts/tw-gate::CLAUDECODE` | `tests/test-tw-gate-ci.sh::workflows edited on the task branch`; `tests/test-tw-gate-ci.sh::inside Claude Code TW_GH is not honoured`; `tests/test-tw-gate-ci.sh::red run` | partial | A `gh` earlier on `PATH` (a script the agent wrote) can answer green; the owner's `ci_gate` names a workflow the kit cannot check runs the gate; a workflow changed on the delivery branch itself counts. The local gate cache is as forgeable (TM-24) |
| TM-34 | A metrics snapshot that is committed or shared carries task names, commit subjects, prompts or who wrote what | B5 | I | Task ids hashed with the repository's root commit unless `--raw-ids`: `template/scripts/metrics/tw-metrics::def tid_out`; authors counted as classes only: `template/scripts/metrics/tw-metrics::def author_classes`; transcripts of a sibling project are not read: `template/scripts/metrics/tw-metrics::a sibling project whose name starts the same` | `tests/test-tw-metrics.sh::output carries no`; `tests/test-tw-metrics.sh::sibling project left out` | partial | Anyone with the repository can recompute the hashes; model names, dates, counts and costs are printed; a `--raw-ids` output can still be committed by hand. `/teamwright:metrics` pre-approves running the project's `scripts/metrics/tw-metrics`, a file an agent can edit (open gap 2) |
| TM-35 | With an acceptance-round limit, a real defect is filed as a follow-up, or a test gap is called a defect, to pass the limit | B2 | R, T | A `FAIL` needs `defect: behaviour — <observation>`, and after `process.verify.acceptance_rounds` FAIL rounds only `PASS` or `NEEDS_OWNER` is accepted: `template/scripts/hooks/verify-gate.sh::process.verify.acceptance_rounds N`; the follow-up backlog is counted from git: `template/scripts/metrics/tw-metrics::def follow_up_items` | `tests/test-verify-gate.sh::acceptance_rounds: a test gap is not a defect`; `tests/test-verify-gate.sh::acceptance_rounds 1: a second FAIL is refused`; `tests/test-tw-metrics.sh::follow-ups: opened, closed, open at the end` | partial | The `defect:` line is the validator's word; a defect it calls a test gap passes as a follow-up. Off by default; the owner sees returns from acceptance and the open follow-ups side by side in `/teamwright:metrics` |
| TM-36 | A destructive migration or a breaking API change is approved with no way back | B2 | T, D | `APPROVE` of a task whose diff holds a migration, an API contract or production config needs a `## Rollback` section with `Compatible:`; `Compatible: no` is escalated to the owner: `template/scripts/hooks/review-gate.sh::A breaking change is the owner's`, files from `template/scripts/tw-gate::RISKY (--risky <ID>)` | `tests/test-review-gate.sh::a migration without a Rollback section: APPROVE refused`; `tests/test-review-gate.sh::not backward compatible: APPROVE refused, the owner decides`; `tests/test-tw-gate.sh::--risky: migrations and API contracts` | partial | The section and the `Compatible:` line are the developer's and the reviewer's word; no machine check of breaking changes ships with the kit; production config is checked only where `risky_paths.config` names it; the check fails open without `scripts/tw-gate` |

## Attack trees

Goals and paths, not steps. Each leaf names its row.

**Steal a secret**

- Get text in front of the model: an Issue (TM-01), a file or test output (TM-02), an MCP answer (TM-21)
  - Read it from the environment or disk, send it over the network (TM-03). **Nothing stops this in the job.**
  - Or leave it where it will be published: a commit (TM-04), the journal and its cache (TM-05, TM-24)
- Run as code without a model: a dependency (TM-20), an Action (TM-22), a kit release (TM-23)

**Get code into main**

- Directly: push with the job's token (TM-16), the push override (TM-13), a commit DRAIN does not attribute (TM-14)
- Through the process, with forged evidence:
  - a record, stamp or human marker made by a script (TM-07, TM-08), a cached journal or gate result (TM-24), a build cache kept between jobs (TM-32), a green CI run that stands in for the gate (TM-33)
  - a renamed agent (TM-09), gates edited out (TM-10), mode lowered (TM-11), hooks off (TM-12), an exit written by the agent (TM-15)
- Through a person: an honest-looking pull request. The last real check is the owner reading the diff.

## Open gaps

Stated without a promise of a date.

Narrowed in 0.16.0, not closed:

1. **The journal can still store a short token (TM-05).** A flag, a URL with credentials and anything with `:`, `/`, `@` or `=` no longer reach `tools.jsonl`, but a second word of up to 24 letters, digits and dashes is kept as a subcommand, and a short token looks like one.
2. **Writes to gates and settings stop at parsing (TM-09, TM-10, TM-21).** Edit, Write and the shell forms the parser knows reach a person, or are refused with nobody to answer. A script file, a path built at run time and `gate-first` mode are not covered, and a person's approval is not a review. Other executed files (`scripts/tw-*`, `.teamwright/progress.json`) are not on the list. A closed boundary would need a sandbox or a filesystem rule, which would change how the kit runs.
3. **The human exits rest on command text and one environment check (TM-12, TM-13).** A script that clears the environment, removes the pause file or edits git config is not seen, and `--no-verify` still skips the hooks. A hook cannot tell a person from an agent other than through `CLAUDECODE`.
4. **The live behaviour of `ask` and the deny rules was not run.** Hook output and rule presence are tested. That a prompt appears, and that `claude -p` refuses it, comes from Claude Code's documentation.

Missing altogether:

- Evidence of how a model behaves under prompt injection: `tests/test-injection.sh` replays the calls an obeying agent would make through the hooks (`tests/injection/`), but no live run with a model exists yet (#64, second level).
- Isolation: no sandbox settings, no network limit, no scrubbing of the job's environment ships with the kit.
- Tamper evidence for stamps, ledgers and journals.
- A check that a project's repository has branch protection.
- Allow-listing or review of MCP servers after install.
- SAST of the code agents write, and any scan of the kit's own workflows and scripts (#57). The dependency audit of projects: TM-20.

## Checklist comparison

Used after STRIDE, to look for what it missed. Coverage here means "has a row", not "is solved".

**OWASP Top 10 for LLM Applications 2025.** LLM01 Prompt Injection: TM-01, TM-02. LLM02 Sensitive Information Disclosure: TM-03, TM-04, TM-05, TM-29, TM-34. LLM03 Supply Chain: TM-20 to TM-23. LLM05 Improper Output Handling: TM-07, TM-18. LLM06 Excessive Agency: TM-16, TM-17. LLM10 Unbounded Consumption: TM-25. Not applicable to the kit, which holds no model, no embeddings and no product prompt of value: LLM04, LLM07, LLM08. LLM09 Misinformation: the process's reason to exist rather than a threat here (review, verify).

**OWASP Top 10 for Agentic Applications 2026.** Compared against secondary summaries only: the OWASP page was opened, the document itself was not read, so the names may differ from the original. Goal hijack: TM-01, TM-02. Tool misuse: TM-17, TM-18. Identity and privilege abuse: TM-06, TM-09, TM-16. Agentic supply chain: TM-21 to TM-23. Unexpected code execution: TM-19, TM-20. Memory and context poisoning: TM-07, TM-24. Inter-agent communication: records between roles, TM-07, TM-15. Cascading failures: TM-24, TM-25. Human-agent trust exploitation: TM-15, TM-26. Rogue agents: TM-10, TM-13.

## Out of scope

The same limits as [SECURITY.md](../../SECURITY.md#scope): `--no-verify`, `gate-first` warnings, a script or program writing files directly, shell forms the deny list does not match, an agent definition named `code-reviewer`, ledgers on another machine. They have rows here because they are real; they are not treated as vulnerabilities in the kit.

Also out of scope: the product a project builds; security of Claude Code, the model provider and GitHub themselves; a host already compromised; a malicious owner.

## Keeping this current

Update this file in the same change when a change touches hooks, the state guard, the installer's writes, the autonomous sketch, pre-approved commands, or adds a way to run without a person. Changing a row's status needs the code and the test, not a sentence. A reported bypass gets a fix or a row. Reread the whole document at each minor release; `make test` catches only references that went stale, not reasoning that did.
