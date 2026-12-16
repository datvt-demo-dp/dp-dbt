# Developer entry points.
#
# Note: this project is Snowflake-only, by design. `parse`, `lint` and `docs`
# work offline; anything that builds or tests a model needs credentials in .env.
SHELL := /bin/bash
.DEFAULT_GOAL := help

VENV := .venv
DBT  := $(VENV)/bin/dbt
FLUFF := $(VENV)/bin/sqlfluff

export DBT_PROFILES_DIR := $(CURDIR)

.PHONY: help
help: ## Show this help
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'

$(VENV): pyproject.toml
	uv venv -p 3.12 $(VENV)
	uv sync --group dev
	@touch $(VENV)

.PHONY: install
install: $(VENV) deps ## Create the virtualenv and install dbt packages

.PHONY: deps
deps: $(VENV) ## Install dbt packages
	$(DBT) deps

# --- offline checks (no warehouse needed) ----------------------------------
.PHONY: parse
parse: $(VENV) ## Validate the project: Jinja, refs, YAML, tests
	$(DBT) parse --no-partial-parse

.PHONY: lint
lint: $(VENV) ## Lint the SQL with sqlfluff (Jinja templater, no connection)
	$(FLUFF) lint .

.PHONY: format
format: $(VENV) ## Apply sqlfluff's fixes
	$(FLUFF) fix --force .

.PHONY: check
check: parse lint ## Every check that works without Snowflake credentials

# --- warehouse (needs .env) -------------------------------------------------
.PHONY: build
build: $(VENV) ## dbt build: models, tests and unit tests
	$(DBT) build

.PHONY: snapshot
snapshot: $(VENV) ## Run the snapshots only
	$(DBT) snapshot

.PHONY: test
test: $(VENV) ## Data tests only
	$(DBT) test

.PHONY: unit-test
unit-test: $(VENV) ## Unit tests only; the SCD2 logic lives or dies here
	$(DBT) test --select "test_type:unit"

.PHONY: freshness
freshness: $(VENV) ## Check how stale the landing zone is
	$(DBT) source freshness

.PHONY: full-refresh
full-refresh: $(VENV) ## Rebuild every incremental model from the landing zone
	$(DBT) build --full-refresh --exclude "resource_type:snapshot"

.PHONY: docs
docs: $(VENV) ## Generate and serve the documentation site
	$(DBT) docs generate
	$(DBT) docs serve

.PHONY: clean
clean: ## Remove target/, logs/ and installed packages
	$(DBT) clean || true
	rm -rf target logs dbt_packages
