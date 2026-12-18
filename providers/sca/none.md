---
capability: sca
provider: none
requires: []
---

# none — no dependency audit

`scripts/tw-sec` runs only the lockfile rule: a manifest whose dependencies changed must come with its lockfile. Known vulnerable or malicious packages are not looked up.

## Rules for agents

- **Add a package through the package manager**, not by editing the manifest: the lockfile must resolve it.
- **Check the name** before adding a package: a misspelled or invented name installs whatever is published under it. A new dependency is recorded as a decision in the task.
