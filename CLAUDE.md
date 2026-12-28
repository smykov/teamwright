# CLAUDE.md

Guidance for agents working on **teamwright itself** — the Claude Code plugin and the kit it installs. The files a user's project receives live in `template/`; this file is not one of them.

## Layout

- `skills/` — plugin commands (`/teamwright:adopt`, `init`, `requirements`, `flow`, `router` and the stage commands (`analyze`, `red-tests`, `implement`, `review`, `verify`), `parallel`, `incident`, `sprint`, `groom`, `status`, `progress`, `blockers`, `settings`, `update`, `improve`, `metrics`, `feedback`, `reconfigure`).
- `template/` — what gets installed into a project: `AGENTS.md`, role agents, hooks, docs templates, metrics CLI and the weekly snapshot (`tw-metrics`), and the tools agents run (`tw-gate`, `tw-test`, `tw-mutants`, `tw-sec`, `tw-eval`, `tw-req` and others).
- `docs/process/` — process reference; copied into projects on install, linked from the role files.
- `providers/<capability>/<provider>.md` — tool adapters rendered into `AGENTS.md` and the role files.
- `scripts/` — installer (`tw-install.py`), router (`tw-next.py`), progress report (`tw-progress.py`, the owner's page `tw-dashboard.py` with `tw-dashboard-page.py`, spec tool lists `tw-features.py`), sprint candidates (`tw-sprint.py`), what waits for the owner (`tw-blockers.py`), the queue on GitHub (`tw-github.py`), readiness for the contour (`tw-ready.py`), backlog facts and grooming checks (`tw-groom.py`), setup doctor (`tw-doctor.py`), context-tool check (`tw-context.py`), process data (`tw-process.py`), parallel worktrees (`tw-parallel.py`), release check, threat-model check (`check-threat-model.py`).
- `tests/` — regression tests in throwaway git repos (`tests/run.sh`).
- `examples/` — the offline demo (`make demo`, run by `tests/test-demo.sh`) and its recorder.
- `docs/security/threat-model.md` — threats, controls and open gaps; update it in the change that touches hooks, the installer or the autonomous sketch.
- `docs/design-decisions.md` — why the kit is shaped the way it is; `docs/usage.md` — user guide; `CONTRIBUTING.md` — the same rules for people.

## Checks

Run before every commit: `make test`, `make lint`, `make scan`. Before tagging: `make release-check`.

## Rules

- A change to a hook, the installer or the router comes with a test that fails without it.
- Everything here reads as published: no hosts, IPs, absolute paths, names of real projects, clients or people, no secrets. Examples are generic.
- User-facing files are in English.
- Anything that changes what the plugin ships (`skills/`, `scripts/`, `template/`, `providers/`, `docs/process/`) bumps `version` in `.claude-plugin/plugin.json` and `marketplace.json` together and gets a `CHANGELOG.md` entry. The `next` branch is the exception: its one channel commit removes the version (CONTRIBUTING, Branches and channels); never merge `next`.
- The process stays fixed, tools stay pluggable: no hook may depend on a specific tool.
- `template/docs/failures.md` ships empty — incidents belong to the project that has them.
- Metrics come from git and logs, never from an agent's self-report.
