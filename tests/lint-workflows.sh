#!/usr/bin/env bash
# actionlint and zizmor over the kit's own workflows and the example workflow of
# docs/usage.md. A missing tool is skipped locally; REQUIRE_TOOLS=1 (CI) makes it a failure.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
dir="$(mktemp -d)" || exit 1
trap 'rm -rf "$dir"' EXIT
mkdir -p "$dir/.github/workflows"
cp .github/workflows/*.yml "$dir/.github/workflows/"
python3 - docs/usage.md "$dir/.github/workflows/usage-example.yml" <<'PY' || exit 1
import re, sys
blocks = [b for b in re.findall(r"```yaml\n(.*?)```", open(sys.argv[1], encoding="utf-8").read(), re.S)
          if re.search(r"^on:", b, re.M) and re.search(r"^jobs:", b, re.M)]
if len(blocks) != 1:
    sys.exit("docs/usage.md: expected one example workflow, found %d" % len(blocks))
open(sys.argv[2], "w", encoding="utf-8").write(blocks[0])
PY
rc=0
run() {  # run TOOL ARGS...
  if command -v "$1" >/dev/null 2>&1; then
    "$@" && echo "$1: ok" || rc=1
  elif [ -n "${REQUIRE_TOOLS:-}" ]; then
    echo "$1: not installed"; rc=1
  else
    echo "$1: not installed, skipped"
  fi
}
run actionlint "$dir"/.github/workflows/*.yml
run zizmor --offline --no-progress "$dir/.github/workflows"
exit "$rc"
