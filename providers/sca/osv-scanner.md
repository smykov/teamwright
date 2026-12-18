---
capability: sca
provider: osv-scanner
detect:
  commands: [osv-scanner]
requires: []
---

# osv-scanner — dependency audit over the lockfiles

[OSV-Scanner](https://github.com/google/osv-scanner) checks the packages a lockfile pins against the [OSV database](https://osv.dev): known vulnerabilities, and known malicious packages (`MAL-` ids). One tool for npm, yarn, pnpm, pip/poetry/uv, composer, cargo, go, bundler, pub, maven/gradle lockfiles.

## Install

Sources (checked 2026-12-16): [installation](https://google.github.io/osv-scanner/installation/), [releases](https://github.com/google/osv-scanner/releases). A single binary: download the release for the platform, check its checksum, put it on `PATH` (on a CI runner: pin the version and the checksum, as for gitleaks). It queries the OSV API: the machine needs to reach `api.osv.dev`.

`scripts/tw-sec` runs `osv-scanner scan source --format json --recursive <dir>` over a throwaway copy of the manifests and lockfiles. Another command: `security.sca_command` in `.teamwright/config.yml`.

## Rules for agents

- **Before handing over a change that adds, removes or updates a dependency**, run `scripts/tw-sec --for-task <ID>`. Exit 1: a new finding at or above the threshold, or a manifest committed without its lockfile — update or replace the package (a version without the advisory), or drop it. Exit 3: the tool is missing — say so in your report; it is not a pass.
- **Add a package through the package manager**, not by editing the manifest: the lockfile must resolve it (the pre-commit hook refuses a manifest whose dependencies changed without its lockfile).
- **Check the name** before adding a package: a misspelled or invented name installs whatever is published under it. A package you cannot find in the registry's own search, or one published days ago with a name close to a popular one, is a question for the owner.
- **Never silence a finding** (an ignore entry, a lowered `security.threshold`, `tools.sca: none`): an exception is the owner's decision.
