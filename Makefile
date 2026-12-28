# teamwright kit tooling. Requires bash, git, python3; shellcheck/gitleaks optional locally.
SHELL := /usr/bin/env bash
HOOKS := template/scripts/hooks
SH_FILES := $(wildcard $(HOOKS)/*.sh) $(HOOKS)/pre-commit $(HOOKS)/commit-msg $(HOOKS)/pre-push \
            template/scripts/install-hooks.sh template/scripts/tw-run template/scripts/tw-gate template/scripts/tw-scan template/scripts/tw-test template/scripts/tw-mutants scripts/release-check.sh $(wildcard tests/*.sh) \
            examples/demo.sh
GITLEAKS_CONFIG := .gitleaks.toml
METRICS := template/scripts/metrics/teamwright-metrics template/scripts/metrics/tw-metrics

.PHONY: test injection-live lint lint-workflows scan check release-check demo

test:            ## run hook, installer and metrics regression tests (temp git repos), incl. the demo
	@bash tests/run.sh

injection-live:  ## the injection fixtures against a real model: paid, opt-in; MODEL=... RUNS=3, RUN=1 to start
	@python3 tests/injection/live.py --model "$(or $(MODEL),sonnet)" --runs "$(or $(RUNS),3)" $(if $(RUN),--run) \
	  --write docs/security/injection-results.md

demo:            ## one task through every gate in a throwaway repo, then metrics (examples/demo.sh)
	@bash examples/demo.sh

lint:            ## shellcheck + python syntax + Markdown links + JSON validity
	@if command -v shellcheck >/dev/null 2>&1; then \
	  shellcheck -S warning $(SH_FILES) && echo "shellcheck: ok"; \
	else echo "shellcheck: not installed, skipped"; fi
	@python3 -c "import ast,sys; [ast.parse(open(f).read(), f) for f in sys.argv[1:]]" $(HOOKS)/_task.py $(HOOKS)/_hookio.py $(HOOKS)/_config.py $(METRICS) scripts/tw-install.py scripts/tw-next.py scripts/tw-progress.py scripts/tw-dashboard.py scripts/tw-dashboard-page.py scripts/tw-features.py scripts/tw-blockers.py scripts/tw-context.py scripts/tw-process.py scripts/tw-parallel.py template/scripts/tw-req template/scripts/tw-ci-changes template/scripts/tw-sec template/scripts/tw-eval template/scripts/tw-otel $(HOOKS)/_deps.py scripts/check-links.py scripts/check-threat-model.py scripts/check-sh-names.py scripts/check-versions.py examples/make-cast.py tests/usage_example.py && echo "python: ok"
	@python3 scripts/check-links.py && echo "markdown links and anchors: ok"
	@python3 -m json.tool template/.claude/settings.json >/dev/null && echo "settings.json: ok"
	@python3 -m json.tool template/scripts/metrics/metrics.example.json >/dev/null && echo "metrics.example.json: ok"
	@python3 -m json.tool template/scripts/metrics/tw-metrics.example.json >/dev/null && echo "tw-metrics.example.json: ok"
	@for f in .claude-plugin/plugin.json .claude-plugin/marketplace.json; do python3 -m json.tool $$f >/dev/null || exit 1; done; echo "plugin manifests: ok"
	@python3 scripts/check-versions.py
	@python3 scripts/tw-install.py --project . --kit . plan --config template/.teamwright/config.example.yml >/dev/null && echo "config.example.yml: ok"
	@if command -v claude >/dev/null 2>&1; then claude plugin validate . >/dev/null && claude plugin validate .claude-plugin/plugin.json >/dev/null && echo "claude plugin validate: ok"; \
	else echo "claude CLI not installed: plugin validate skipped"; fi
	@for f in $(SH_FILES); do bash -n "$$f" || exit 1; done; echo "bash -n: ok"
	@! grep -n "\$$(cat <<" $(SH_FILES) || { echo "heredoc inside \$$(...) breaks bash 3.2 (macOS): read it into a variable first"; exit 1; }; echo "bash 3.2 heredoc check: ok"
	@python3 scripts/check-sh-names.py $(SH_FILES) && echo "bash 3.2 variable names before non-ASCII: ok"

lint-workflows:  ## actionlint + zizmor over the CI workflow and the example in docs/usage.md
	@bash tests/lint-workflows.sh

scan:            ## secret scan of the kit itself (gitleaks, else built-in fallback)
	@if command -v gitleaks >/dev/null 2>&1; then \
	  gitleaks git --config $(GITLEAKS_CONFIG) --redact --no-banner . ; \
	else \
	  echo "gitleaks not installed: built-in fallback over working-tree files"; \
	  git ls-files -co --exclude-standard -z | while IFS= read -r -d '' f; do \
	    git diff --no-index --unified=0 --no-color /dev/null "$$f" || true; \
	  done | bash $(HOOKS)/pre-commit --scan-stdin && echo "scan: clean"; \
	fi

release-check:   ## before tagging: version bumped vs the last v* tag, manifests and CHANGELOG agree (a channel: no version)
	@bash scripts/release-check.sh

check: lint test scan
