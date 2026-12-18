#!/usr/bin/env python3
"""Turns dbt's `run_results.json` into one Discord message.

A dbt failure is only actionable if you know *which* node failed and why. The
default alert -- "the task exited non-zero" -- sends somebody to the logs; this
puts the failing node names and the first line of each error in the message.
"""

from __future__ import annotations

import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

COLOUR_FAILURE = 0xD64550
COLOUR_WARNING = 0xE3A008
MAX_NODES_SHOWN = 15


def load_results(path: Path) -> list[dict[str, Any]]:
    if not path.exists():
        print(f"{path} does not exist; nothing to report.", file=sys.stderr)
        return []
    with path.open() as handle:
        return list(json.load(handle).get("results", []))


def summarise(results: list[dict[str, Any]]) -> tuple[list[str], list[str]]:
    failures: list[str] = []
    warnings: list[str] = []
    for result in results:
        node = result.get("unique_id", "?").split(".")[-1]
        status = result.get("status")
        message = (result.get("message") or "").splitlines()
        first_line = message[0][:160] if message else ""
        if status in {"error", "fail", "runtime error"}:
            failures.append(f"`{node}` — {status}{f': {first_line}' if first_line else ''}")
        elif status == "warn":
            warnings.append(f"`{node}` — {first_line or 'warning'}")
    return failures, warnings


def post(webhook: str, payload: dict[str, Any]) -> None:
    request = urllib.request.Request(  # noqa: S310 - the URL is a configured webhook
        webhook,
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=15) as response:  # noqa: S310
        if response.status >= 300:
            raise RuntimeError(f"Discord returned {response.status}")


def main() -> int:
    environment = os.environ.get("DBT_TARGET", "unknown")
    webhook = os.environ.get("DISCORD_WEBHOOK_URL")
    results = load_results(Path(sys.argv[1] if len(sys.argv) > 1 else "target/run_results.json"))
    failures, warnings = summarise(results)

    if not failures and not warnings:
        print("dbt reported no failures or warnings.")
        return 0

    lines = []
    if failures:
        lines.append(f"**{len(failures)} failed**")
        lines.extend(failures[:MAX_NODES_SHOWN])
        if len(failures) > MAX_NODES_SHOWN:
            lines.append(f"...and {len(failures) - MAX_NODES_SHOWN} more")
    if warnings:
        lines.append(f"\n**{len(warnings)} warned**")
        lines.extend(warnings[:MAX_NODES_SHOWN])

    description = "\n".join(lines)[:4000]
    print(description)

    # Terraform seeds the secret with `replace-me`, so "set" has to mean "is a URL".
    if not webhook or not webhook.startswith(("https://", "http://")):
        print("DISCORD_WEBHOOK_URL is not a webhook URL; not posting.", file=sys.stderr)
        return 0

    try:
        post(
            webhook,
            {
                "username": "dbt",
                "embeds": [
                    {
                        "title": f"[{environment}] dbt reported {len(failures)} failure(s)",
                        "description": description,
                        "color": COLOUR_FAILURE if failures else COLOUR_WARNING,
                    }
                ],
            },
        )
    except (urllib.error.URLError, RuntimeError) as exc:
        print(f"Could not post to Discord: {exc}", file=sys.stderr)
        return 0
    print("Notification sent.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
