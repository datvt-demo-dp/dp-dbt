#!/usr/bin/env python3
"""Compares the workspace marts with the simulator's answer key.

Two kinds of check, because they catch different mistakes:

* exact: the marts must equal `summary.json`, which the simulator computed from
  its own state without SQL. A wrong join, window or boundary shows up here.
* planted: the patterns must come out near their documented targets. A mart that
  is arithmetically right but answers the wrong question shows up here.

Exits 1 if anything fails.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import sys
from pathlib import Path
from typing import Any

import snowflake.connector
from snowflake.connector.cursor import SnowflakeCursor

ROOT = Path(__file__).resolve().parents[2]
#: Your schemas in nonprod, and the key file of the user that owns them.
PREFIX = os.environ.get("DEV_PREFIX", "dat_dev")
KEY = Path(os.environ.get("DEV_KEY", ROOT / f"data-platform-infra/.keys/snowflake_{PREFIX}_key.p8"))
#: The simulator is calibrated to about this; sampling error comes on top.
MODEL_SLACK = 0.03
#: Net revenue retention is a ratio of dollars, so a binomial error does not fit.
NDR_TOLERANCE = 0.12


class Report:
    """Collects results and prints them as they come."""

    def __init__(self) -> None:
        self.failures = 0

    def add(self, ok: bool, name: str, detail: str) -> None:
        self.failures += not ok
        print(f"{'ok  ' if ok else 'FAIL'}  {name:<46} {detail}")

    def rate(self, name: str, target: float, hits: float, n: float, error: float = 0.0) -> None:
        """A proportion, within 2.5 standard errors plus the calibration slack."""
        rate = hits / n
        allowed = MODEL_SLACK + 2.5 * (error or math.sqrt(target * (1 - target) / n))
        self.add(
            abs(rate - target) <= allowed,
            name,
            f"measured {rate:.3f}  target {target:.2f} ±{allowed:.3f}  n={n:.0f}",
        )


def one(db: SnowflakeCursor, sql: str) -> tuple[Any, ...]:
    [row] = db.execute(sql).fetchall()
    return row


def check_exact(db: SnowflakeCursor, key: dict[str, Any], report: Report) -> None:
    for column, name in (("active_workspaces", "messaged"), ("opened_workspaces", "opened")):
        expected = {
            (cohort, int(period)): count
            for cohort, entry in key["cohorts"].items()
            for period, count in entry[name].items()
            if int(period) <= 23
        }
        measured = {
            (str(cohort), period): count
            for cohort, period, count in db.execute(
                f"select cohort_month, period_number, {column}"
                " from mart_workspace_retention_cohorts"
            ).fetchall()
            if count
        }
        wrong = sum(expected.get(k) != measured.get(k) for k in expected.keys() | measured.keys())
        report.add(
            bool(expected) and not wrong,
            f"exact: {name} workspaces",
            f"{len(expected)} cells, {wrong} differ",
        )

    sizes = dict(
        db.execute(
            "select cast(cohort_month as varchar), max(workspaces)"
            " from mart_workspace_retention_cohorts group by 1"
        ).fetchall()
    )
    expected_sizes = {cohort: entry["size"] for cohort, entry in key["cohorts"].items()}
    report.add(sizes == expected_sizes, "exact: cohort sizes", f"{len(sizes)} cohorts")

    expected_mrr = {
        (*group.split("|"), int(period)): amount
        for group, periods in key["mrr"].items()
        for period, amount in periods.items()
    }
    measured_mrr = {
        (str(month), model, billing, period): float(mrr)
        for month, model, billing, period, mrr in db.execute(
            "select first_paid_month, pricing_model, billing_period, period_number, mrr_usd"
            " from mart_workspace_revenue_retention where mrr_usd > 0"
        ).fetchall()
    }
    expected_mrr = {k: v for k, v in expected_mrr.items() if v > 0}
    wrong = sum(
        abs(expected_mrr.get(k, 0) - measured_mrr.get(k, 0)) > 0.005
        for k in expected_mrr.keys() | measured_mrr.keys()
    )
    report.add(
        bool(expected_mrr) and not wrong,
        "exact: MRR by cohort",
        f"{len(expected_mrr)} cells, ${sum(expected_mrr.values()):,.0f}, {wrong} differ",
    )


def check_planted(db: SnowflakeCursor, key: dict[str, Any], report: Report) -> None:
    targets = key["targets"]
    for segment in ("small", "smb_mid", "enterprise"):
        hits, n = one(
            db,
            "select active_workspaces, workspaces from mart_workspace_retention_segments"
            f" where dimension = 'segment' and dimension_value = '{segment}'"
            " and period_number = 12",
        )
        name = f"month_12_retention_{segment}"
        report.rate(name, targets[name], hits, n)

    # Enterprise starts too high and is too few to show a gain, so the
    # same-segment figure pools the other two by size.
    gains, weights, variance = 0.0, 0.0, 0.0
    for segment in ("small", "smb_mid"):
        cells = {
            value.rsplit(" / ", 1)[1]: (rate, n)
            for value, rate, n in db.execute(
                "select dimension_value, retention_rate, workspaces"
                " from mart_workspace_retention_segments where dimension = 'segment_era'"
                f" and dimension_value like '{segment} / %' and period_number = 3"
            ).fetchall()
        }
        early, n_early = cells["first_6_cohorts"]
        late, n_late = cells["latest_6_cohorts"]
        weight = n_early + n_late
        gains += float(late - early) * weight
        weights += weight
        variance += weight**2 * (
            float(early * (1 - early)) / n_early + float(late * (1 - late)) / n_late
        )
    same_segment = gains / weights
    report.rate(
        "late_minus_early_same_segment",
        targets["late_minus_early_same_segment"],
        gains,
        weights,
        error=math.sqrt(variance) / weights,
    )
    early_all, late_all = (
        float(
            one(
                db,
                "select retention_rate from mart_workspace_retention_segments"
                f" where dimension = 'era' and dimension_value = '{era}' and period_number = 3",
            )[0]
        )
        for era in ("first_6_cohorts", "latest_6_cohorts")
    )
    report.add(
        0 < late_all - early_all < same_segment,
        "blended gain is smaller than same-segment gain",
        f"{late_all - early_all:+.3f} vs {same_segment:+.3f}",
    )

    reached, kept, missed, missed_kept = one(
        db,
        "select reached_workspaces, reached_and_retained, missed_workspaces, missed_and_retained"
        " from mart_workspace_magic_moment where message_threshold = 2000",
    )
    name = "retained_if_2000_messages_by_day_30"
    report.rate(name, targets[name], kept, reached)
    report.rate("retained_if_not", targets["retained_if_not"], missed_kept, missed)

    for model in ("flat", "per_seat"):
        ratio, customers = one(
            db,
            "select sum(mrr_usd) / sum(starting_mrr_usd), sum(customers)"
            f" from mart_workspace_revenue_retention where pricing_model = '{model}'"
            " and period_number = 12 and is_complete",
        )
        target = targets[f"ndr_12_{model}"]
        report.add(
            abs(float(ratio) - target) <= NDR_TOLERANCE,
            f"ndr_12_{model}",
            f"measured {float(ratio):.3f}  target {target:.2f} ±{NDR_TOLERANCE}  n={customers}",
        )

    paying, using = one(
        db,
        "select sum(paying_customers) / sum(customers), sum(using_customers) / sum(customers)"
        " from mart_workspace_revenue_retention"
        " where billing_period = 'annual' and period_number = 11 and is_complete",
    )
    report.add(
        paying == 1 and using < 0.95,
        "annual plans hide churn until renewal",
        f"month 11: paying {paying:.3f}, using {using:.3f}",
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--summary", type=Path, default=ROOT / "data-platform-simulators/.local/summary.json"
    )
    args = parser.parse_args()
    key = json.loads(args.summary.read_text())
    report = Report()
    connection = snowflake.connector.connect(
        account="HJLFWEB-HO45750",
        user=PREFIX,
        role="NONPROD_DEVELOPER",
        warehouse="NONPROD_REPORTING_WH",
        database="NONPROD",
        schema=f"{PREFIX}_marts",
        private_key_file=str(KEY),
    )
    with connection, connection.cursor() as db:
        check_exact(db, key, report)
        check_planted(db, key, report)
    print(f"\n{report.failures} check(s) failed." if report.failures else "\nAll checks passed.")
    return 1 if report.failures else 0


if __name__ == "__main__":
    sys.exit(main())
