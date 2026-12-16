#!/usr/bin/env python3
"""Merges finished pull requests one at a time, so nothing waits for a person or an agent.

A pull request is finished when it is open, not a draft, not labeled `hold`, from this
repository, up to date with main and green: every check on its head passed (or was skipped),
including the macOS build when it changes Mac code.

Each run moves the oldest pull request that isn't stuck one step forward:
  - behind main: bring it up to date and start CI on it;
  - green: squash-merge it, then start the release (merges made with the Actions token don't
    start workflows by themselves);
  - CI still running: wait for the next run.
Pull requests that conflict or fail are skipped; the daily report lists them.

Needs GH_TOKEN and GITHUB_REPOSITORY. DRY_RUN=1 only prints.
"""
import json
import os
import subprocess
import sys

REPO = os.environ["GITHUB_REPOSITORY"]
DRY = os.environ.get("DRY_RUN") == "1"
MAC_PATHS = ("App/", "Packages/", "project.yml", "scripts/", ".github/workflows/ci.yml")
MAC_CHECK = "Build app (macOS)"
OK = {"success", "skipped", "neutral"}


def api(path, method="GET", **fields):
    cmd = ["gh", "api", "-X", method, f"repos/{REPO}/{path}"]
    for key, value in fields.items():
        cmd += ["-f", f"{key}={value}"]
    out = subprocess.run(cmd, check=True, capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def act(what, *args, **kwargs):
    print(("[dry run] " if DRY else "") + what)
    if not DRY:
        return api(*args, **kwargs)


def checks(sha):
    runs = api(f"commits/{sha}/check-runs?per_page=100")["check_runs"]
    return [(r["name"], r["status"], r["conclusion"]) for r in runs]


def is_release_bookkeeping(commit):
    message = commit["commit"]["message"]
    return commit["author"] is not None and commit["author"]["login"] == "github-actions[bot]" and "[skip ci]" in message


def changes_mac(number):
    files = api(f"pulls/{number}/files?per_page=100")
    return any(f["filename"].startswith(MAC_PATHS) for f in files)


def state(pr):
    """One of: conflict, behind, running, failed, untested, green."""
    number, sha = pr["number"], pr["head"]["sha"]
    full = api(f"pulls/{number}")
    if full["mergeable_state"] == "dirty":
        return "conflict"
    # Commits on main the branch doesn't have, leaving out the release's own release-notes commits:
    # they only move lines in RELEASE_NOTES.md, so re-testing every branch after each would loop.
    missing = api(f"compare/{sha}...main")["commits"]
    if any(not is_release_bookkeeping(commit) for commit in missing):
        return "behind"
    runs = checks(sha)
    if not runs or any(status != "completed" for _, status, _ in runs):
        return "running"
    if any(conclusion not in OK for _, _, conclusion in runs):
        return "failed"
    if changes_mac(number) and not any(name == MAC_CHECK and c == "success" for name, _, c in runs):
        return "untested"  # Mac code changed but the macOS build never ran on this head.
    return "green"


def main():
    prs = api("pulls?state=open&sort=created&direction=asc&per_page=100")
    for pr in prs:
        number, ref = pr["number"], pr["head"]["ref"]
        labels = {label["name"] for label in pr["labels"]}
        if pr["draft"] or "hold" in labels or pr["head"]["repo"]["full_name"] != REPO or pr["user"]["login"].endswith("[bot]"):
            continue
        current = state(pr)
        print(f"#{number} {pr['title']}: {current}")
        if current in ("conflict", "failed"):
            continue
        if current == "behind":
            try:
                act(f"Bring #{number} up to date with main", f"pulls/{number}/update-branch", "PUT")
            except subprocess.CalledProcessError as error:
                # For example when main changed workflow files, which the Actions token may not push.
                print(f"Couldn't update #{number}: {error.stderr.strip()}. Its author has to merge main.")
                continue
            act(f"Run CI on {ref}", "actions/workflows/ci.yml/dispatches", "POST", ref=ref)
        elif current == "untested":
            act(f"Run CI with the macOS build on {ref}", "actions/workflows/ci.yml/dispatches", "POST", ref=ref)
        elif current == "green":
            act(f"Merge #{number}", f"pulls/{number}/merge", "PUT", merge_method="squash",
                sha=pr["head"]["sha"], commit_title=f"{pr['title']} (#{number})")
            act("Start the release", "actions/workflows/release.yml/dispatches", "POST", ref="main")
        # One pull request at a time: the next one moves on the next run.
        return
    print("Nothing to merge.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"{error.cmd}: {error.stderr}")
