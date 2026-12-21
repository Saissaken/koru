#!/usr/bin/env python3
"""Comments on draft pull requests that look finished, so their author hears about it.

A draft is left out of the merge bot. When its checks are all green and nothing was pushed for
30 minutes, the author probably forgot to mark it ready (a CI run started by hand reports to
nobody, and #213 waited six hours this way). One comment per head commit; a comment wakes an
agent that watches the pull request. Drafts labeled `hold` are left alone.

Needs GH_TOKEN and GITHUB_REPOSITORY.
"""
import datetime
import json
import os
import subprocess

REPO = os.environ["GITHUB_REPOSITORY"]
IDLE_MINUTES = 30
MARK = "<!-- draft-nudge -->"
OK = {"success", "skipped", "neutral"}


def api(path, *fields):
    args = ["gh", "api", f"repos/{REPO}/{path}"]
    for field in fields:
        args += ["-f", field]
    out = subprocess.run(args, check=True, capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def finished(sha):
    """True when the head has checks and every latest run of each one passed."""
    latest = {}
    for run in api(f"commits/{sha}/check-runs?per_page=100")["check_runs"]:
        if run["name"] not in latest or run["id"] > latest[run["name"]]["id"]:
            latest[run["name"]] = run
    return bool(latest) and all(r["status"] == "completed" and r["conclusion"] in OK for r in latest.values())


def idle_minutes(sha, now):
    commit = api(f"commits/{sha}")["commit"]["committer"]["date"]
    pushed = datetime.datetime.fromisoformat(commit.replace("Z", "+00:00"))
    return (now - pushed).total_seconds() / 60


def main():
    now = datetime.datetime.now(datetime.timezone.utc)
    for pr in api("pulls?state=open&per_page=100"):
        number, sha = pr["number"], pr["head"]["sha"]
        if not pr["draft"] or any(label["name"] == "hold" for label in pr["labels"]):
            continue
        minutes = idle_minutes(sha, now)
        if minutes < IDLE_MINUTES or not finished(sha):
            continue
        comments = api(f"issues/{number}/comments?per_page=100")
        if any(c["body"].startswith(f"{MARK} {sha}") for c in comments):
            continue
        body = (f"{MARK} {sha}\nEvery check is green on this draft and nothing was pushed for "
                f"{minutes:.0f} minutes. If it's done, mark it ready for review so the merge bot "
                "takes it; if not, add the `hold` label.")
        api(f"issues/{number}/comments", f"body={body}")
        print(f"#{number}: nudged ({minutes:.0f} min idle, green)")


if __name__ == "__main__":
    main()
