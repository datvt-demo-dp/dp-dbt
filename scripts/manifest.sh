#!/usr/bin/env bash
# Moves an environment's deployed manifest in and out of S3, for slim CI.
#
# `dbt build --select state:modified+ --defer --state .` needs the manifest of
# the environment it is comparing against. Keeping it in S3 rather than in a
# GitHub artifact means a pull request can defer to whatever is actually
# deployed, not to whatever the last CI run happened to produce.
set -euo pipefail

usage() {
  echo "usage: manifest.sh <download|upload> <environment>" >&2
  exit 2
}

ACTION="${1:-}"
ENVIRONMENT="${2:-}"
[[ -n "$ACTION" && -n "$ENVIRONMENT" ]] || usage

BUCKET="${DBT_ARTIFACTS_BUCKET:?DBT_ARTIFACTS_BUCKET is not set}"
KEY="s3://${BUCKET}/${ENVIRONMENT}/manifest.json"
STATE_DIR="${DBT_STATE_DIR:-./state}"

case "$ACTION" in
  download)
    mkdir -p "$STATE_DIR"
    if aws s3 cp "$KEY" "${STATE_DIR}/manifest.json" --only-show-errors; then
      echo "Deferring to ${KEY}"
      echo "has_manifest=true" >> "${GITHUB_OUTPUT:-/dev/null}"
    else
      # The first ever run has nothing to defer to. That is not an error; it
      # just means this build cannot be a slim one.
      echo "No manifest at ${KEY} yet; this build will not be slim."
      echo "has_manifest=false" >> "${GITHUB_OUTPUT:-/dev/null}"
    fi
    ;;
  upload)
    [[ -f target/manifest.json ]] || { echo "target/manifest.json is missing" >&2; exit 1; }
    aws s3 cp target/manifest.json "$KEY" --only-show-errors
    # Kept alongside the manifest so a failed build can be explained later.
    if [[ -f target/run_results.json ]]; then
      aws s3 cp target/run_results.json \
        "s3://${BUCKET}/${ENVIRONMENT}/run_results-$(date -u +%Y%m%dT%H%M%SZ).json" \
        --only-show-errors
    fi
    echo "Published the manifest to ${KEY}"
    ;;
  *)
    usage
    ;;
esac
