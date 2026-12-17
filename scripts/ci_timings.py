#!/usr/bin/env python3
"""Measure how long CI takes, from the GitHub Actions API.

Prints a Markdown report: per job, the median (p50) and p90 run time and the time spent
waiting for a runner; per step, the slowest ones. docs/CI_TIMINGS.md keeps the history.

Usage: scripts/ci_timings.py [--runs N] [--repo owner/name]
Needs the GitHub CLI (`gh`) signed in, or GH_TOKEN in the environment.
"""

from __future__ import annotations

import argparse
import json
import subprocess
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone

WORKFLOWS = ("CI", "Release", "Security")


def api(path: str) -> dict:
    out = subprocess.run(["gh", "api", path], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def seconds(start: str | None, end: str | None) -> float | None:
    if not start or not end:
        return None
    parse = lambda s: datetime.fromisoformat(s.replace("Z", "+00:00"))  # noqa: E731
    return (parse(end) - parse(start)).total_seconds()


def percentile(values: list[float], fraction: float) -> float:
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, int(len(ordered) * fraction))]


def collect(repo: str, max_runs: int) -> tuple[list[dict], str]:
    runs: list[dict] = []
    page = 1
    while len(runs) < max_runs:
        batch = api(f"repos/{repo}/actions/runs?status=completed&per_page=100&page={page}")["workflow_runs"]
        if not batch:
            break
        runs += [r for r in batch if r["name"] in WORKFLOWS and r["conclusion"] in ("success", "failure")]
        page += 1
    runs = runs[:max_runs]
    since = min((r["created_at"] for r in runs), default="")
    with ThreadPoolExecutor(max_workers=8) as pool:
        pages = pool.map(lambda r: api(f"repos/{repo}/actions/runs/{r['id']}/jobs?per_page=100"), runs)
    jobs = [job for page_ in pages for job in page_["jobs"] if job["conclusion"] == "success"]
    return jobs, since


def report(jobs: list[dict], since: str) -> str:
    run_time: dict[str, list[float]] = defaultdict(list)
    queue: dict[str, list[float]] = defaultdict(list)
    steps: dict[tuple[str, str], list[float]] = defaultdict(list)
    for job in jobs:
        key = f"{job['workflow_name']} / {job['name']}"
        if (took := seconds(job["started_at"], job["completed_at"])) is not None:
            run_time[key].append(took)
        if (waited := seconds(job["created_at"], job["started_at"])) is not None:
            queue[key].append(max(0.0, waited))
        for step in job.get("steps", []):
            if step["conclusion"] == "success" and (took := seconds(step.get("started_at"), step.get("completed_at"))):
                steps[(key, step["name"])].append(took)

    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    lines = [f"Measured {now} from {len(jobs)} successful jobs since {since}.", ""]
    lines += ["| Job | Runs | p50 | p90 | Wait for runner p50 | p90 |", "|---|---:|---:|---:|---:|---:|"]
    for key, values in sorted(run_time.items(), key=lambda kv: -percentile(kv[1], 0.5)):
        waits = queue[key] or [0.0]
        lines.append(
            f"| {key} | {len(values)} | {percentile(values, .5):.0f}s | {percentile(values, .9):.0f}s "
            f"| {percentile(waits, .5):.0f}s | {percentile(waits, .9):.0f}s |"
        )
    lines += ["", "Slowest steps (p50 of 10 s or more):", "", "| Job | Step | Runs | p50 | p90 |", "|---|---|---:|---:|---:|"]
    for (key, name), values in sorted(steps.items(), key=lambda kv: -percentile(kv[1], 0.5)):
        if percentile(values, 0.5) >= 10:
            lines.append(f"| {key} | {name} | {len(values)} | {percentile(values, .5):.0f}s | {percentile(values, .9):.0f}s |")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--runs", type=int, default=200, help="how many recent runs to read (default 200)")
    parser.add_argument("--repo", default="Saissaken/koru")
    args = parser.parse_args()
    jobs, since = collect(args.repo, args.runs)
    print(report(jobs, since))


if __name__ == "__main__":
    main()
