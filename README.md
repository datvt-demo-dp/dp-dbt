# data-platform-dbt

dbt models, tests and the `dbt-runner` image for the AWS + Snowflake data
platform.

| Repository | Holds |
| --- | --- |
| [`data-platform-infra`](https://github.com/il-demo-datvt/data-platform-infra) | Terraform for AWS and Snowflake |
| [`data-platform-pipelines`](https://github.com/il-demo-datvt/data-platform-pipelines) | dlt ingestion and Airflow |
| **`data-platform-dbt`** | this repository |
| [`data-platform-simulators`](https://github.com/vuthanhdatt/data-platform-simulators) | the simulated sources that fill the landing zone |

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
INTERMEDIATE     cohorts, activity, attribution. Ephemeral.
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

Inputs and expectations are written as SQL rather than dicts, so every column's
type is explicit — a timestamp compared against a string literal is the usual
way a unit test passes for the wrong reason.

### Invariant tests — `tests/`

Six singular tests assert the properties any point-in-time join depends on,
across every history model at once (`macros/scd2_models.sql` lists them, so a
new history model is covered without touching five test files):

* no two versions of a key are in force at the same moment;
* exactly one current version per key — not two, and not zero;
* each version starts exactly where the previous one ended;
* two consecutive versions never share a `row_hash`;
* versions run 1, 2, 3 … with nothing missing — the failure mode
  `delete+insert` on the business key exists to prevent;
* every key that reached the landing zone is in the history.

Plus `assert_restated_ad_days_keep_latest_revision`: exactly one revision of a
restated advertising day survives into staging, and it is the highest.

### Data tests

Uniqueness, not-null, accepted values, referential integrity,
ranges, and the arithmetic relationships that should always hold —
`clicks <= impressions`, `conversions <= clicks`,
`active_users <= cohort_users`, `daily <= weekly <= monthly` active users, and
retention that cannot increase with time.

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
| `mart_user_retention_cohorts` | the retention triangle |
| `mart_daily_active_users` | DAU / WAU / MAU and stickiness |
| `mart_campaign_roi` | CAC, cost per signup, return on ad spend |
| `mart_budget_change_results` | Customers won and what they cost, before and after a budget review |
| `mart_acquisition_to_teams` | What became of the teams a campaign's users created |
| `mart_acquisition_retention` | **retention by what acquired the user** |
| `mart_workspace_retention_cohorts`, `mart_workspace_retention_segments` | do teams keep sending messages, by cohort and by segment |
| `mart_workspace_revenue_retention`, `mart_workspace_revenue_monthly` | does revenue from existing teams grow |
| `mart_workspace_engagement_daily`, `mart_workspace_magic_moment` | how often teams use the app, and what lasting ones do early |
| `mart_member_retention` | do the people in a team stay |

`mart_acquisition_retention` is the model the whole platform exists to produce.
A campaign with the lowest cost per signup is not the best campaign if the users
it buys never come back, so cost and week-4 retention are reported together,
along with cost per *retained* user.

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
```

Your Snowflake user and key come from `scripts/snowflake-developer.sql` in
`data-platform-infra`. Another developer sets `DEV_PREFIX`.

**What `make check` does and does not prove.** `dbt parse` validates every
Jinja template, every `ref` and `source`, all the YAML, and all the data
and unit tests. `sqlfluff lint` parses the rendered SQL as Snowflake — the
only check on the SQL itself that needs no warehouse, which is why the Jinja
templater is configured with stubs in `sqlfluff_libs/` instead of the dbt
templater. Neither executes anything: a model can parse and lint cleanly and
still be wrong about the data. `make build` is the real gate.

### Team workspaces

Workspaces are part of the application database, so their models sit with the
other app models (`stg_app__workspace*`, `int_workspace_*`, `marts/retention`).

**Before deploying to nonprod:** its landing schema needs the five workspace
tables, including `workspaces.created_by_user_id`, which the simulator does not
create yet. Without them the CI and deploy builds fail.

`make workspace-check` compares the marts with the simulator's answer key.
`make dashboard` builds the retention dashboard, and the return-on-ad-spend one, in the
local Metabase, reading
`DAT_DEV_MARTS`. It needs `METABASE_API_KEY=...` in `.env.metabase`.

The findings are in [docs/retention-report.md](docs/retention-report.md).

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
* **`image`** — builds `ghcr.io/il-demo-datvt/data-platform-dbt`, with the dbt
  packages vendored in so a run never depends on dbt Hub. Trivy results go to
  code scanning.
* **deploy** — swaps the image in the `<env>-dbt-runner` task definition, then
  runs `dbt snapshot` and `dbt build` so the environment matches the code that
  was just merged. Terraform still owns the task definition's cpu, memory,
  roles, secrets and logging. Airflow runs the family's latest ACTIVE revision,
  so Airflow is never redeployed for a model change.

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
| `DOCKERHUB_USERNAME` / `DOCKERHUB_TOKEN` | repository secrets | optional; lift Docker Hub's anonymous pull limit for `moby/buildkit`, which `setup-buildx-action` fetches. The image's own bases come from GHCR and the AWS public ECR mirror, so nothing else here touches Docker Hub |
| `DBT_ARTIFACTS_BUCKET`, `AWS_REGION` | repository variables | manifest location, region |

## Conventions

* Schemas are named for themselves — `generate_schema_name` returns the custom
  schema rather than dbt's `marts_staging` style, so the warehouse layout
  matches the pipeline's vocabulary. The `ci` target is the exception: there
  everything goes into the one throwaway schema.
* Staging models never collapse a CDC log. Deduplicating there would destroy
  the history the SCD2 models are built from.
* `dbt_project.yml` sets dbt's strict flags (`require_generic_test_arguments_property`
  and friends), so the project cannot drift back onto YAML shapes that dbt 2.0
  removes.
* `dbt_expectations` comes from `metaplane`, not `calogica` — the original has
  not been maintained since the end of 2024. The macro namespace is unchanged.
