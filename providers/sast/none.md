---
capability: sast
provider: none
requires: []
---

# none — no static analysis

`scripts/tw-sec` does not analyse the changed code. The reviewer reads the change for injection, unsafe deserialisation, weak crypto and hard-coded credentials; nothing checks it mechanically.

## Rules for agents

- **Never build a query, a shell command or a path from input by string concatenation**: use the parameterised API.
