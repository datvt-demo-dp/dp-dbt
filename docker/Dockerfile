# dbt-runner image.
#
# Owned by this repository rather than the pipelines one, so a model change
# ships without touching Airflow: the deploy registers a new revision of the
# `<env>-dbt-runner` task definition, and Airflow runs the family's latest
# ACTIVE revision.
FROM ghcr.io/astral-sh/uv:0.9.9-python3.12-bookworm-slim AS builder

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app

COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv \
    uv sync --locked --no-dev --no-install-project


FROM python:3.12-slim-bookworm AS runtime

RUN apt-get update \
    && apt-get install --no-install-recommends -y git ca-certificates \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --create-home --uid 10001 --shell /usr/sbin/nologin dbt

ENV PATH="/app/.venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    DBT_PROFILES_DIR=/app \
    # dbt writes target/ and logs/; /tmp is the only writable mount the task
    # needs, so the root filesystem can stay read-only.
    DBT_TARGET_PATH=/tmp/target \
    DBT_LOG_PATH=/tmp/logs

COPY --from=builder --chown=dbt:dbt /app/.venv /app/.venv

WORKDIR /app
COPY --chown=dbt:dbt dbt_project.yml packages.yml package-lock.yml profiles.yml ./
COPY --chown=dbt:dbt macros ./macros
COPY --chown=dbt:dbt models ./models
COPY --chown=dbt:dbt snapshots ./snapshots
COPY --chown=dbt:dbt tests ./tests
COPY --chown=dbt:dbt unit_tests ./unit_tests

# Packages are vendored into the image so a run never depends on dbt Hub being
# reachable, and so the image is a complete, reproducible artefact.
RUN dbt deps --no-version-check && chown -R dbt:dbt /app/dbt_packages

USER dbt

HEALTHCHECK NONE

ENTRYPOINT []
CMD ["dbt", "build"]
