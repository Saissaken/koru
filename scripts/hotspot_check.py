#!/usr/bin/env python3
"""Fails a pull request that grows a file many pull requests edit at once.

The files and their limits are in .github/hotspots.txt. A pull request opened before
GRANDFATHERED_BEFORE only gets a warning, so work already in flight isn't blocked; it moves
its additions into files of its own when it next merges main, if it can.

Usage: hotspot_check.py <base-ref>   (run in a checkout with full history)
"""
import json
import os
import subprocess
import sys

GRANDFATHERED_BEFORE = "2026-12-16T10:00:00Z"
HOTSPOTS = ".github/hotspots.txt"
OVERRIDE_LABEL = "hotspot-ok"


def limits():
    out = {}
    with open(HOTSPOTS, encoding="utf-8") as f:
        for line in f:
            line = line.split("#", 1)[0].strip()
            if line:
                path, limit = line.split()
                out[path] = int(limit)
    return out


def growth(base):
    # Net lines (added minus removed), not lines added: moving a whole section out of a shared
    # doc into a file of its own shrinks the doc, so that move always passes.
    diff = subprocess.run(["git", "diff", "--numstat", f"{base}...HEAD"],
                          check=True, capture_output=True, text=True).stdout
    out = {}
    for row in diff.splitlines():
        added, removed, path = row.split("\t", 2)
        if added != "-":
            out[path] = int(added) - int(removed)
    return out


def pull_request():
    path = os.environ.get("GITHUB_EVENT_PATH")
    if not path or not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f).get("pull_request") or {}


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else "origin/main"
    pr = pull_request()
    labels = {label["name"] for label in pr.get("labels", [])}
    grandfathered = pr.get("created_at", "9999") < GRANDFATHERED_BEFORE
    grown = growth(base)
    over = [(path, grown[path], limit) for path, limit in limits().items() if grown.get(path, 0) > limit]
    if not over:
        print("Hot files: no file grows past its limit.")
        return 0
    level = "warning" if grandfathered or OVERRIDE_LABEL in labels else "error"
    for path, lines, limit in over:
        print(f"::{level} file={path}::{path} grows by {lines} lines (limit {limit}). Many pull requests edit "
              "this file at once; put new work in a file of its own (CLAUDE.md, \"Working in parallel\").")
    if level == "warning":
        print("Not failing: " + ("opened before the rule." if grandfathered else f"labeled {OVERRIDE_LABEL}."))
        return 0
    return 1


if __name__ == "__main__":
    sys.exit(main())
