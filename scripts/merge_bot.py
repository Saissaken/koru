#!/usr/bin/env python3
"""Merges finished pull requests one at a time, so nothing waits for a person or an agent.

A pull request is finished when it is open, not a draft, not labeled `hold`, from this
repository, merges into main without conflicts, and is green: every check on its head passed
(or was skipped), including the macOS build when it changes Mac code.

It doesn't wait to re-test a branch on top of the newest main: that cost 5 to 10 minutes per
pull request and per merge. Main's own release build (macOS, with a launch check) is the
integration test, and while it is red the bot stops merging, so a bad combination can't pile up.

Each run merges every finished pull request, oldest first, then starts one release for all of
them (merges made with the Actions token don't start workflows by themselves). If a pull
request changes Mac code but the macOS build never ran on its head, the bot starts CI for it.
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
# Workflows that check main. Merges made with the Actions token don't start them, so the bot
# starts them after each batch; while one is red, nothing else merges.
MAIN_CHECKS = ("release.yml", "ci.yml", "security.yml")
# Lines that decide which updates every Mac trusts. A change to them never merges by itself:
# with the bot merging anything green, a pull request could otherwise swap the update key.
UPDATE_TRUST = ("SUPublicEDKey", "SUFeedURL", "SPARKLE_ED_PRIVATE_KEY")
UPDATE_TRUST_FILES = ("project.yml", "App/Info.plist", ".github/workflows/release.yml")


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


def main_is_red():
    """The latest finished run on main failed, for any of the workflows that check main."""
    for workflow in MAIN_CHECKS:
        runs = api(f"actions/workflows/{workflow}/runs?branch=main&status=completed&per_page=5")["workflow_runs"]
        finished = [r for r in runs if r["conclusion"] in ("success", "failure")]
        if finished and finished[0]["conclusion"] == "failure":
            print(f"Main is red: {workflow} failed ({finished[0]['html_url']}).")
            return True
    return False


def changes_mac(number):
    files = api(f"pulls/{number}/files?per_page=100")
    return any(f["filename"].startswith(MAC_PATHS) for f in files)


def changes_update_trust(number):
    """The pull request adds or removes a line naming the update key or the update feed."""
    for f in api(f"pulls/{number}/files?per_page=100"):
        if f["filename"] not in UPDATE_TRUST_FILES:
            continue
        for line in (f.get("patch") or "").splitlines():
            if line[:1] in "+-" and not line.startswith(("+++", "---")) and any(k in line for k in UPDATE_TRUST):
                return True
    return False


def state(pr):
    """One of: conflict, update-trust, running, failed, untested, green."""
    number, sha = pr["number"], pr["head"]["sha"]
    full = api(f"pulls/{number}")
    if full["mergeable_state"] == "dirty":
        return "conflict"
    if changes_update_trust(number):
        return "update-trust"  # Changes the update key or feed: never merged by the bot.
    runs = checks(sha)
    if not runs or any(status != "completed" for _, status, _ in runs):
        return "running"
    if any(conclusion not in OK for _, _, conclusion in runs):
        return "failed"
    if changes_mac(number) and not any(name == MAC_CHECK and c == "success" for name, _, c in runs):
        return "untested"  # Mac code changed but the macOS build never ran on this head.
    return "green"


def main():
    if main_is_red():
        print("Not merging until main is green again. Fix-it PRs labeled `fix-main` still merge.")
        main_red = True
    else:
        main_red = False
    merged = 0
    prs = api("pulls?state=open&sort=created&direction=asc&per_page=100")
    for pr in prs:
        number, ref = pr["number"], pr["head"]["ref"]
        labels = {label["name"] for label in pr["labels"]}
        if main_red and "fix-main" not in labels:
            continue
        if pr["draft"] or "hold" in labels or pr["head"]["repo"]["full_name"] != REPO or pr["user"]["login"].endswith("[bot]"):
            continue
        current = state(pr)
        print(f"#{number} {pr['title']}: {current}")
        if current == "untested":
            act(f"Run CI with the macOS build on {ref}", "actions/workflows/ci.yml/dispatches", "POST", ref=ref)
        elif current == "green":
            try:
                act(f"Merge #{number}", f"pulls/{number}/merge", "PUT", merge_method="squash",
                    sha=pr["head"]["sha"], commit_title=f"{pr['title']} (#{number})")
                merged += 1
            except subprocess.CalledProcessError as error:
                # Main moved under it and now it conflicts: its author merges main.
                print(f"Couldn't merge #{number}: {error.stderr.strip()}")
    if merged:
        # One release for everything merged in this run.
        for workflow in MAIN_CHECKS:
            act(f"Start {workflow} on main", f"actions/workflows/{workflow}/dispatches", "POST", ref="main")
    else:
        print("Nothing to merge.")


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"{error.cmd}: {error.stderr}")
