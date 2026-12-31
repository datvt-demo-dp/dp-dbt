# dp-dbt

dbt models, tests and the `dbt-runner` image for the AWS + Snowflake data
platform. The [organization page](https://github.com/datvt-demo-dp) has the
overview of the whole platform; this file explains how the warehouse is built.

**[Browse the documentation site](https://datvt-demo-dp.github.io/dp-dbt/)**: every
model and column, with column-level lineage, as deployed to nonprod.

## The shape of the warehouse

```
LANDING          append-only, written by dlt. Every version of every row,
                 including deleted ones. Never updated.
    ↓
STAGING          cleaned, deduplicated, still one row per change where that
                 matters. Views.
    ↓
RAW_HISTORY      Type 2 history, derived from the CDC log. Incremental.
SNAPSHOTS        Type 2 history of the API source, polled. dbt snapshots.
    ↓
INTERMEDIATE     cohorts, activity, attribution. Views.
    ↓
MARTS            dimensions, facts and the retention / marketing marts. Tables.
```

Everything from `STAGING` down can be dropped and rebuilt from `LANDING` alone.
The one exception is `SNAPSHOTS`, and that is the point of keeping it (below).

## Two ways to build a Type 2 history, deliberately

This project builds SCD2 twice, by different means, because the two sources give
different guarantees and pretending otherwise would be the real mistake.

### `raw_history/` — derived from the CDC log

`macros/scd2_from_cdc.sql` builds a history from the append-only landing zone.
Postgres logical replication gives a complete change log, so:

* **every** change gets its own version, including several to one key between
  two runs;
* a hard delete closes the window, marked `is_deleted`, instead of the row
  simply disappearing;
* the whole table can be dropped and rebuilt, and an incremental run produces
  the same result as a full refresh. "Replayable" is a property, not a claim.

An incremental run finds the keys touched by a load it has not seen, rebuilds
**every** version of those keys from the full landing history, and replaces them
with `delete+insert`. Rebuilding whole keys rather than appending versions is
what keeps the two paths identical.

### `snapshots/` — polled

`ads_campaigns_snapshot.sql` is an ordinary dbt snapshot, and it is the right
tool for its source: the advertising API has **no** change log, so polling
`updated_at` is the only way to know anything changed. Its limits are the
source's limits — a campaign changed twice between runs is genuinely
indistinguishable from one changed once, and no model could recover the
difference.

Its cost is that it cannot be rebuilt: the history exists nowhere else. So it is
excluded from `--full-refresh` and runs as its own Airflow task before the model
build, where a long build can never delay the poll.

**A snapshot would be the wrong tool for the application database**, where the
change log exists and keeps every intermediate version. Using one there would
throw away history the platform went to some trouble to capture.

## Tests

```bash
make check       # parse + lint. No warehouse needed.
make unit-test   # the SCD2 logic
make build       # models, data tests and unit tests
```

### Unit tests — `unit_tests/`

The SCD2 unit tests are the most valuable thing in this
repository. They pin down what "a version" means against fixed input, so a
change to the macro that drops a version, inverts a window or mishandles a
delete fails here rather than in a mart three months later:

| Test | Pins down |
| --- | --- |
| `scd2_single_insert_is_one_current_version` | one change, one current version |
| `scd2_tracked_change_opens_a_second_version` | windows meet exactly: no gap, no overlap |
| `scd2_untracked_change_does_not_open_a_version` | an email change is not a version |
| `scd2_delete_closes_the_history` | the deletion time wins over a stale `updated_at` |
| `scd2_two_changes_in_one_batch_both_survive` | why the landing zone is append-only |
| `scd2_clock_skew_cannot_invert_a_window` | `valid_to` never precedes `valid_from` |
| `scd2_initial_snapshot_sorts_before_changes` | a row with no LSN is version 1 |
| `scd2_separate_keys_do_not_interfere` | versioning is per key |

Their inputs and expectations are written as SQL rather than dicts, so every
column's type is explicit — a timestamp compared against a string literal is the
usual way a unit test passes for the wrong reason.

The other unit tests, in `marts.yml` and `retention.yml`, pin down the arithmetic
of the marts: CAC, the budget review, retention and the magic moment, on inputs
small enough to work out by hand.

### Invariant tests — `tests/`

Six singular tests assert the properties any point-in-time join depends on. The
first five cover every history model at once (`macros/scd2_models.sql` lists
them, so a new one is covered without touching the tests):

* no two versions of a key are in force at the same moment;
* exactly one current version per key — not two, and not zero;
* each version starts exactly where the previous one ended;
* two consecutive versions never share a `row_hash`;
* versions run 1, 2, 3 … with nothing missing — the failure mode
  `delete+insert` on the business key exists to prevent;
* every user that reached the landing zone is in the history.

The other singular tests check that nothing is lost or counted twice on the way:

* one revision of a restated advertising day survives, and it is the highest;
* every signup attributed to a campaign is counted against its spend;
* customers won within 60 days match a separate count from the sources;
* the before and after of the budget review add up to the daily table;
* following people from an ad to a workspace loses nobody and counts nobody twice;
* no personal data reaches the marts (below).

### Data tests

Uniqueness, not-null, accepted values, referential integrity,
ranges, and the arithmetic relationships that should always hold —
`clicks <= impressions`, `conversions <= clicks`,
`active_workspaces <= workspaces`, `customers <= workspaces_created`, and every
workspace being active in its first month.

### Personal data

Columns holding personal data carry `meta: {pii: true}` in the YAML of the
staging and history models. `assert_no_personal_data_in_marts` fails if a column
of the same name reaches the marts, the only schema the reporting role can read.
`dim_users` has `email_hash` instead.

## The marts

| Mart | Answers |
| --- | --- |
| `dim_users`, `dim_campaigns` | current state, with attributes as at signup |
| `fct_sessions` | one row per session, with cohort |
| `fct_campaign_performance_daily` | cost and outcome per campaign per day |
| `mart_campaign_roi` | CAC, cost per signup, return on ad spend |
| `mart_budget_change_results` | customers won and what they cost, before and after a budget review |
| `mart_acquisition_funnel` | **from an ad to a customer who stays: spend, signups, workspaces, customers, revenue** |
| `mart_workspace_retention_cohorts` | do workspaces stay, by cohort and by the ad that brought them |
| `mart_workspace_revenue_retention` | do the customers who stay pay more, split the same way |
| `mart_workspace_magic_moment` | what lasting workspaces do early |

People sign up free. **The customer is the workspace** a person creates, once it
pays. `mart_acquisition_funnel` is the model the whole platform exists to
produce: the campaign with the cheapest signups is not the best one if few of
them become customers, or if those customers leave.

The retention marts hold counts and dollars per cohort and source. Sum them over
whatever you compare, then divide; never average the rates.

Two details worth knowing when reading these:

* `platform_conversions` and `converted_signups` are reported side by side and
  never reconciled. The gap between what the ad platform claims and what the
  product can account for is view-through attribution, cross-device matching
  and a platform's own incentives — it is the interesting number, and no model
  should quietly pick a winner.
* Every retention and ROI figure carries an `is_complete` / `is_final` flag.
  A cohort has no week 8 until week 8 has happened, and a recent day's spend is
  still being restated; reporting either as settled makes a chart lie.

## Local development

Local development builds in **your own schemas in the nonprod database**: every
schema is prefixed with your name (`DAT_DEV_STAGING`, `DAT_DEV_MARTS`, ...), so
nothing you do touches the shared ones.

```bash
make install                                  # virtualenv and dbt packages
make check                                    # parse + lint, no credentials needed
make dev                                      # dbt build into dat_dev_*
make dev ARGS="build --select marts.retention" # any dbt command
make dev LANDING_SCHEMA=landing               # same, reading the shared landing data
make docs                                     # the documentation site; run `make dev` first
```

Your Snowflake user and key come from `scripts/snowflake-developer.sql` in
`dp-infra`. Another developer sets `DEV_PREFIX`.

**What `make check` does and does not prove.** `dbt parse` validates every
Jinja template, every `ref` and `source`, all the YAML, and all the data
and unit tests. `sqlfluff lint` parses the rendered SQL as Snowflake — the
only check on the SQL itself that needs no warehouse, which is why the Jinja
templater is configured with stubs in `sqlfluff_libs/` instead of the dbt
templater. Neither executes anything: a model can parse and lint cleanly and
still be wrong about the data. `make build` is the real gate.

### Workspaces

Workspaces are part of the application database, so their models sit with the
other app models (`stg_app__workspace*`, `int_workspace_*`, `marts/retention`).

**Before deploying to nonprod:** its landing schema needs the application and ads
tables. Without them the CI and deploy builds fail, so load the data first.

## CI/CD

```
feature/* ──PR──► nonprod ──(merge: deploy nonprod)──► PR ──► main ──(deploy prod: by hand)
```

* **`static`** — parse and lint. No credentials at all, so a bad reference fails
  in seconds.
* **`slim-build`** — on a pull request: unit tests first, then
  `dbt build --select state:modified+ --defer --state ./state`, against a
  throwaway `DBT_PR_<number>` schema that the PR-close workflow drops. The
  manifest it defers to is fetched from S3, so a pull request compares against
  what is **deployed**, not against whatever the last CI run produced. The first
  ever run has nothing to defer to and builds everything; that is handled, not
  an error.
* **`image`** — builds `ghcr.io/datvt-demo-dp/dp-dbt`, with the dbt
  packages vendored in so a run never depends on dbt Hub.
* **deploy** — saves the image tag in Parameter Store and swaps the image in the
  `<env>-dbt-runner` task definition, then runs `dbt snapshot` and `dbt build` so
  the environment matches the code that was just merged. It also publishes the
  manifest to S3. Airflow runs the family's latest ACTIVE
  revision, so Airflow is never redeployed for a model change.
* **docs** — after a nonprod deploy, [dbdocs](https://github.com/datnguye/dbt-docs)
  builds the documentation site and publishes it to GitHub Pages. Its ERD is drawn
  from the `relationships` tests. Settings are in `dbdocs.yml`.

Failures are reported to Discord with the **failing node names** and the first
line of each error (`scripts/report_dbt_failures.py`), because "the task exited
non-zero" only sends somebody to the logs.

### Secrets and variables

| Name | Where | What |
| --- | --- | --- |
| `AWS_DEPLOY_ROLE_ARN` | environment secret | role GitHub OIDC assumes |
| `DBT_SNOWFLAKE_ACCOUNT` / `_USER` / `_ROLE` / `_WAREHOUSE` / `_DATABASE` | environment secrets | connection |
| `DBT_SNOWFLAKE_PRIVATE_KEY` | environment secret | PKCS#8 key; key-pair auth only |
| `DISCORD_WEBHOOK_URL` | repository secret | failure notifications |
| `DBT_ARTIFACTS_BUCKET` | environment variable | manifest location |
| `DBT_AS_OF_DATE` | environment variable | what the models call today, for the fixed demo dataset. Empty means the real date |
| `AWS_REGION` | repository variable | defaults to `ap-southeast-2` |

## Conventions

* Schemas are named for themselves — `generate_schema_name` returns the custom
  schema rather than dbt's `marts_staging` style, so the warehouse layout
  matches the pipeline's vocabulary. The `ci` target is the exception: there
  everything goes into the one throwaway schema.
* `stg_app__users` never collapses the CDC log: deduplicating there would destroy
  the history the SCD2 model is built from. The other app staging models keep only
  the latest version of each row, because nothing needs their history.
* `dbt_project.yml` sets dbt's strict flags (`require_generic_test_arguments_property`
  and friends), so the project cannot drift back onto YAML shapes that dbt 2.0
  removes.
* `dbt_expectations` comes from `metaplane`, not `calogica` — the original has
  not been maintained since the end of 2024. The macro namespace is unchanged.
