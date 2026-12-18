#!/usr/bin/env python3
"""Opens or updates the "Stuck work" issue: what isn't moving and needs someone.

- Pull requests open for more than two hours.
- Pull requests with failing checks or merge conflicts.
- Drafts whose checks are all green: nobody marked them ready.
- Rows of the Now table in docs/BACKLOG.md that are Planned with no pull request.
- How fast work ships: time from opening to merging each pull request in the last 7 days.

Closes the issue when nothing is stuck. Needs GH_TOKEN and GITHUB_REPOSITORY.
"""
import datetime
import json
import os
import re
import statistics
import subprocess

REPO = os.environ["GITHUB_REPOSITORY"]
TITLE = "Stuck work"
OK = {"success", "skipped", "neutral", None}


def gh(*args):
    out = subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout
    return json.loads(out) if out.strip() else None


def api(path):
    return gh("api", f"repos/{REPO}/{path}")


def report():
    now = datetime.datetime.now(datetime.timezone.utc)
    lines = []
    for pr in api("pulls?state=open&per_page=100"):
        number, title = pr["number"], pr["title"]
        opened = datetime.datetime.fromisoformat(pr["created_at"].replace("Z", "+00:00"))
        hours = (now - opened).total_seconds() / 3600
        problems = []
        if hours > 2:
            problems.append(f"open {hours:.0f} h")
        if api(f"pulls/{number}")["mergeable_state"] == "dirty":
            problems.append("merge conflict")
        runs = api(f"commits/{pr['head']['sha']}/check-runs?per_page=100")["check_runs"]
        failed = sorted({r["name"] for r in runs if r["conclusion"] not in OK})
        if failed:
            problems.append("failing: " + ", ".join(failed))
        elif pr["draft"] and runs and all(r["status"] == "completed" for r in runs):
            problems.append("draft with green checks: mark it ready or label it hold")
        if problems:
            lines.append(f"- [ ] #{number} {title} ({'; '.join(problems)})")

    with open("docs/BACKLOG.md", encoding="utf-8") as f:
        for row in f:
            match = re.match(r"\| (\d+) \| (.+?) \| (.+?) \| Planned \|$", row.strip())
            if match:
                lines.append(f"- [ ] Backlog row {match[1]}, nobody on it: {match[2]} ({match[3]})")
    return lines


def speed():
    """Opened → merged, in minutes, for pull requests merged in the last 7 days."""
    now = datetime.datetime.now(datetime.timezone.utc)
    parse = lambda s: datetime.datetime.fromisoformat(s.replace("Z", "+00:00"))
    times = []
    for pr in api("pulls?state=closed&sort=updated&direction=desc&per_page=100"):
        if pr["merged_at"] and now - parse(pr["merged_at"]) < datetime.timedelta(days=7):
            times.append((pr["number"], (parse(pr["merged_at"]) - parse(pr["created_at"])).total_seconds() / 60))
    if not times:
        return ""
    minutes = [t for _, t in times]
    slowest = sorted(times, key=lambda x: -x[1])[:5]
    return (f"\n## Speed, last 7 days\n\n{len(times)} merged. Opened → merged: median {statistics.median(minutes):.0f} min, "
            f"slowest " + ", ".join(f"#{n} {t:.0f} min" for n, t in slowest) + ".\n")


def main():
    lines = report()
    issues = gh("issue", "list", "--repo", REPO, "--state", "all", "--search", f'"{TITLE}" in:title',
                "--json", "number,state,title")
    issue = next((i for i in issues if i["title"] == TITLE), None)
    if not lines:
        if issue and issue["state"] == "OPEN":
            subprocess.run(["gh", "issue", "close", str(issue["number"]), "--repo", REPO,
                            "--comment", "Nothing is stuck."], check=True)
        print("Nothing is stuck.")
        return
    body = "Updated every day by the Stuck work workflow.\n\n" + "\n".join(lines) + "\n" + speed()
    print(body)
    if issue:
        subprocess.run(["gh", "issue", "edit", str(issue["number"]), "--repo", REPO, "--body", body], check=True)
        if issue["state"] != "OPEN":
            subprocess.run(["gh", "issue", "reopen", str(issue["number"]), "--repo", REPO], check=True)
    else:
        subprocess.run(["gh", "issue", "create", "--repo", REPO, "--title", TITLE, "--body", body], check=True)


if __name__ == "__main__":
    main()
