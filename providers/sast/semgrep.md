---
capability: sast
provider: semgrep
detect:
  commands: [semgrep]
requires: []
---

# semgrep — static analysis of the changed code

[Semgrep](https://semgrep.dev) matches code against rules: injection, unsafe deserialisation, weak crypto, hard-coded credentials and the like, across most languages. `scripts/tw-sec` runs it over copies of the files a task changed, as they are now and as they were before the task, and counts only the findings that are new.

## Install

Sources: [installation](https://semgrep.dev/docs/getting-started/quickstart), [releases](https://github.com/semgrep/semgrep/releases). `pipx install semgrep` (or `pip install semgrep` in a virtual environment); on a CI runner pin the version.

`scripts/tw-sec` runs `semgrep scan --json --quiet --metrics=off --disable-version-check --config p/default <dir>`. `p/default` is fetched from the Semgrep registry, so the machine needs to reach it. To run offline, or with the project's own rules, the owner sets `security.sast_command` in `.teamwright/config.yml`, for example `semgrep scan --json --quiet --metrics=off --config .semgrep.yml {dir}`.

## Rules for agents

- **Before handing over a change**, run `scripts/tw-sec --for-task <ID>`. Exit 1: a new finding at or above `security.threshold` — fix the code the rule points at. Exit 3: the tool is missing — say so in your report; it is not a pass.
- **A false positive or an accepted risk is the owner's decision**: report the rule id, the file and why, and ask for an entry in `.teamwright/sec-exceptions.yml`. Never write that file, a `nosemgrep` comment, a lowered threshold or `tools.sast: none` yourself.
