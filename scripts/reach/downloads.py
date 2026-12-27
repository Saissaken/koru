#!/usr/bin/env python3
"""Keeps a daily history of how many times each Koru download was fetched.

GitHub gives only a running total per file, and a nightly's total disappears when the release is
deleted (the latest 10 stay). So once a day this adds one line with today's totals to a JSONL
file and writes a short report: how many fetches are new since the line before.

Totals count every fetch, not people: scanners, tests and updates are in them. Koru.dmg is what
the website's button gives; Koru.zip is what Homebrew and the app's own updates fetch.

Usage: downloads.py --history FILE --report FILE [--releases FILE] [--today YYYY-MM-DD]
"""
from __future__ import annotations

import argparse
import datetime
import json
import os
import pathlib
import urllib.request

FILES = {"Koru.dmg": "dmg", "Koru.zip": "zip"}


def fetch_releases() -> list[dict]:
    releases, page = [], 1
    while True:
        request = urllib.request.Request(
            f"https://api.github.com/repos/{os.environ['GITHUB_REPOSITORY']}/releases?per_page=100&page={page}",
            headers={"Authorization": f"Bearer {os.environ['GH_TOKEN']}", "Accept": "application/vnd.github+json"})
        with urllib.request.urlopen(request, timeout=60) as response:
            batch = json.load(response)
        releases += batch
        if len(batch) < 100:
            return releases
        page += 1


def totals(releases: list[dict]) -> dict:
    """{"v331": {"stable": True, "zip": 100}}: the fetches so far of each build's downloads."""
    out = {}
    for release in releases:
        counts = {FILES[a["name"]]: a["download_count"] for a in release["assets"] if a["name"] in FILES}
        if counts and not release["draft"]:
            out[release["tag_name"]] = {"stable": not release["prerelease"], **counts}
    return out


def new_since(before: dict, now: dict) -> dict:
    """New fetches by kind and channel. A total that went down (a replaced file) starts again at
    zero; a release deleted since then has nothing left to count."""
    out = {"dmg": {"stable": 0, "nightly": 0}, "zip": {"stable": 0, "nightly": 0}}
    for tag, build in now.items():
        channel = "stable" if build["stable"] else "nightly"
        for kind in out:
            count, old = build.get(kind, 0), before.get(tag, {}).get(kind, 0)
            out[kind][channel] += count - old if count >= old else count
    return out


def record(history: list[dict], builds: dict, today: str) -> list[dict]:
    """History with today's line, replacing one already written today."""
    kept = [line for line in history if line["date"] < today]
    line = {"date": today, "builds": builds}
    if kept:
        line["since"] = kept[-1]["date"]
        line["new"] = new_since(kept[-1]["builds"], builds)
    return [*kept, line]


def report(history: list[dict]) -> str:
    lines = ["# Koru downloads", "",
             "New fetches of each file since the line before. They count fetches, not people:",
             "scanners, tests and updates are included. About one fetch per new file is automatic.", "",
             "| Date | Koru.dmg, stable | Koru.dmg, nightly | Koru.zip, stable | Koru.zip, nightly |",
             "|---|---:|---:|---:|---:|"]
    for line in reversed(history[-60:]):
        if "new" in line:
            new = line["new"]
            lines.append(f"| {line['date']} | {new['dmg']['stable']} | {new['dmg']['nightly']} "
                         f"| {new['zip']['stable']} | {new['zip']['nightly']} |")
        else:
            lines.append(f"| {line['date']} | first day | | | |")
    lines += ["", f"## Totals on {history[-1]['date']}", "", "| Build | Channel | Koru.dmg | Koru.zip |", "|---|---|---:|---:|"]
    for tag, build in history[-1]["builds"].items():
        lines.append(f"| {tag} | {'Stable' if build['stable'] else 'Nightly'} "
                     f"| {build.get('dmg', '–')} | {build.get('zip', '–')} |")
    return "\n".join(lines) + "\n"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--history", type=pathlib.Path, required=True)
    parser.add_argument("--report", type=pathlib.Path, required=True)
    parser.add_argument("--releases", type=pathlib.Path, help="read the releases from a file instead of GitHub")
    parser.add_argument("--today", default=datetime.datetime.now(datetime.timezone.utc).date().isoformat())
    args = parser.parse_args()
    releases = json.loads(args.releases.read_text()) if args.releases else fetch_releases()
    builds = totals(releases)
    if not builds:
        raise SystemExit("GitHub lists no release with a Koru download.")
    history = [json.loads(line) for line in args.history.read_text().splitlines()] if args.history.exists() else []
    history = record(history, builds, args.today)
    for path in (args.history, args.report):
        path.parent.mkdir(parents=True, exist_ok=True)
    args.history.write_text("".join(json.dumps(line) + "\n" for line in history))
    args.report.write_text(report(history))
    print(report(history))


if __name__ == "__main__":
    main()
