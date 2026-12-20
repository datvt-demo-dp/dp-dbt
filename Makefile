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

# --- your own schemas in nonprod ---------------------------------------------
# Same code, same database, schemas prefixed with yours. Reads your own landing
# zone; LANDING_SCHEMA=landing reads the shared one instead.
DEV_PREFIX ?= dat_dev
LANDING_SCHEMA ?= $(DEV_PREFIX)_landing
DEV_KEY ?= ../data-platform-infra/.keys/snowflake_$(DEV_PREFIX)_key.p8
ARGS ?= build
# Optional and git-ignored. DBT_AS_OF_DATE=2026-12-01 there fixes what the
# models call today, for a dataset that has stopped moving.
-include .env.dev

.PHONY: dev
dev: $(VENV) ## dbt against your own schemas: make dev ARGS="build --select marts.retention"
	DBT_TARGET=local DBT_DEV_PREFIX=$(DEV_PREFIX) DBT_LANDING_SCHEMA=$(LANDING_SCHEMA) \
	DBT_AS_OF_DATE=$(DBT_AS_OF_DATE) \
	DBT_SNOWFLAKE_ACCOUNT=HJLFWEB-HO45750 DBT_SNOWFLAKE_DATABASE=NONPROD \
	DBT_SNOWFLAKE_USER=$(DEV_PREFIX) DBT_SNOWFLAKE_ROLE=NONPROD_DEVELOPER \
	DBT_SNOWFLAKE_WAREHOUSE=NONPROD_TRANSFORMING_WH \
	DBT_SNOWFLAKE_PRIVATE_KEY="$$(cat $(DEV_KEY))" \
	$(DBT) $(ARGS)

.PHONY: image
image: ## Build the dbt-runner image the local Airflow runs
	docker build -f docker/Dockerfile -t data-platform/dbt-runner:local .

.PHONY: workspace-check
workspace-check: $(VENV) ## Compare your workspace marts with the simulator's answer key
	DEV_PREFIX=$(DEV_PREFIX) DEV_KEY=$(DEV_KEY) $(VENV)/bin/python scripts/check_answer_key.py

.PHONY: dashboard
dashboard: $(VENV) ## Build the ROAS and workspace dashboards in the local Metabase
	DEV_PREFIX=$(DEV_PREFIX) DEV_KEY=$(DEV_KEY) $(VENV)/bin/python scripts/metabase_dashboard.py

.PHONY: docs
docs: $(VENV) ## Generate and serve the documentation site
	$(DBT) docs generate
	$(DBT) docs serve

.PHONY: clean
clean: ## Remove target/, logs/ and installed packages
	$(DBT) clean || true
	rm -rf target logs dbt_packages
