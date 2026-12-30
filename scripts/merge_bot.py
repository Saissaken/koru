#!/usr/bin/env python3
"""Merges finished pull requests one at a time, so nothing waits for a person or an agent.

A pull request is finished when it is open, not a draft, not labeled `hold`, from this
repository, merges into main without conflicts, and is green: every check on its head passed
(or was skipped), including the macOS build when it changes Mac code.

Before merging, it checks the batch as main will be: it merges every candidate into a copy of
main on the runner and runs the checks that are cheap there (English, privacy, and the core
tests in Swift when a candidate touches BrowserCore). A pull request whose CI ran before a new
check existed, or that only breaks next to another one, is held back with a comment instead of
turning main red. The macOS release build on main stays the integration test for Mac code.

Each run merges every pull request that passes, oldest first, then starts one release for all
of them (merges made with the Actions token don't start workflows by themselves). If a pull
request changes Mac code but the macOS build never ran on its head, the bot starts CI for it.
Pull requests that conflict or fail are skipped; the stuck-work report lists them.
While main is red, a fix merged since the failure (by hand, which starts no workflow) gets the
checks on main started again, so main can turn green without waiting for another merge.

Needs GH_TOKEN and GITHUB_REPOSITORY. DRY_RUN=1 only prints.
"""
import base64
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone

REPO = os.environ["GITHUB_REPOSITORY"]
DRY = os.environ.get("DRY_RUN") == "1"
MAC_PATHS = ("App/", "Packages/", "project.yml", "scripts/autoconsent/", ".github/workflows/ci.yml")


def is_mac_path(name):
    """Same paths as the `mac` filter in ci.yml: shell scripts in scripts/ are part of the Mac build."""
    return name.startswith(MAC_PATHS) or (name.startswith("scripts/") and name.endswith(".sh") and name.count("/") == 1)
MAC_CHECK = "Build app (macOS)"
OK = {"success", "skipped", "neutral"}
# Workflows that check main. Merges made with the Actions token don't start them, so the bot
# starts them after each batch; while one is red, nothing else merges.
MAIN_CHECKS = ("release.yml", "ci.yml", "security.yml")
# What decides which updates every Mac trusts, and what guards it. A change to any of it never
# merges by itself: with the bot merging anything green, a pull request could otherwise swap the
# update key, point Sparkle at another feed or fork, or get a job into the `release` environment
# that holds the signing key. The repository owner merges these by hand.
UPDATE_TRUST_FILES = (
    ".github/workflows/sign.yml",      # the only job with the signing key
    ".github/workflows/developer-id.yml",  # the only job with the Developer ID
    "scripts/developer-id/release.sh",     # what that job runs
    "scripts/developer-id/sign.sh",
    "scripts/built_entitlements.py",
    "scripts/developer-id/setup.sh",       # what makes the Developer ID secret
    "security/developer-id.txt",           # whether releases use it
    "scripts/sparkle_sign.py",         # what that job runs
    "scripts/publish-appcast.sh",      # writes the feed every install reads
    "scripts/appcast.py",
    "scripts/merge_bot.py",            # these rules
    "scripts/privacy-check.py",        # the check that keeps the key in sign.yml
    "App/Info.plist",
    "Packages/BrowserKit/Sources/BrowserUI/Updater.swift",
)
# Lines that name the update key, the feed or Sparkle's checks, in any file.
UPDATE_TRUST_WORDS = ("SUPublicEDKey", "SUFeedURL", "SPARKLE_ED_PRIVATE_KEY", "SURequireSignedFeed",
                      "SUVerifyUpdateBeforeExtraction", "SUAllowsKeyRotationBeforeExtraction",
                      "feedURLString", "setFeedURL", "sparkle_sign")
# Files where any line that mentions Sparkle, an environment or a secret counts too.
UPDATE_TRUST_SCOPED = ("Package.swift", "Package.resolved", "project.yml", ".github/workflows/")
UPDATE_TRUST_SCOPED_WORDS = ("sparkle", "environment:", "secrets", "workflow_call", "uses: ./")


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


# GitHub keeps at most 1000 check runs per suite; this is far past any head's.
MAX_CHECK_PAGES = 50


def check_runs(sha):
    """Every check run on a commit, page by page. One page holds 100: a head with more (smoke areas
    re-run a few times) hid a failed run on a later page (WF-1). Never more pages than GitHub has."""
    runs = []
    for page in range(1, MAX_CHECK_PAGES + 1):
        data = api(f"commits/{sha}/check-runs?per_page=100&page={page}")
        batch = data["check_runs"]
        runs += batch
        if len(batch) < 100 or len(runs) >= data.get("total_count", len(runs) + 1):
            break
    return runs


def checks(sha):
    """The latest run of each check on a commit: a re-run replaces the cancelled or failed one."""
    latest = latest_runs(check_runs(sha))
    return [(r["name"], *settled(r)) for r in latest.values()]


# Jobs that only report on a run. "Report a run started by hand" wakes this bot as its last
# step, so it is often still running when the bot reads the checks; it says nothing about the code.
REPORTERS = {"Report a run started by hand"}


def latest_runs(runs):
    """The newest run of each check by name. A skipped run never hides a real one: a push to a
    claude/** branch adds a skipped "Build app (macOS)" after the PR's real build, and taking it
    made a green head look untested and started a second full build (PR 440)."""
    latest = {}
    for run in sorted(runs, key=lambda r: r["id"]):
        if run["name"] in REPORTERS:
            continue
        earlier = latest.get(run["name"])
        if run["conclusion"] == "skipped" and earlier and earlier["conclusion"] != "skipped":
            continue
        latest[run["name"]] = run
    return latest


def settled(run):
    """A check run's (status, conclusion), trusting what finished over a status GitHub didn't update.

    GitHub sometimes leaves a check run "in_progress" after its job ended: #232 sat green a day on
    a gitleaks run that had a conclusion and whose workflow run had completed. A run with a
    conclusion is done; one still running after an hour is done if its check suite is."""
    status, conclusion = run["status"], run["conclusion"]
    if status == "completed":
        return status, conclusion
    if conclusion:
        print(f"  {run['name']}: GitHub says {status} but it ended {conclusion}; counting it as done.")
        return "completed", conclusion
    started = run.get("started_at")
    if started and minutes_since(started) > 60 and run.get("check_suite"):
        suite = api(f"check-suites/{run['check_suite']['id']}")
        if suite["status"] == "completed":
            print(f"  {run['name']}: GitHub says {status}, but its workflow ended {suite['conclusion']}; counting that.")
            return "completed", suite["conclusion"]
    return status, conclusion


def main_is_red():
    """The latest finished run on main failed, for any of the workflows that check main.

    Scheduled runs don't count: they look for drift (the smoke test, app benchmarks on a Mac) that
    no merge caused, and holding every merge until someone pushes to main doesn't fix it."""
    red = False
    for workflow in MAIN_CHECKS:
        runs = api(f"actions/workflows/{workflow}/runs?branch=main&status=completed&per_page=10")["workflow_runs"]
        finished = [r for r in runs if r["conclusion"] in ("success", "failure") and r["event"] != "schedule"]
        if finished and finished[0]["conclusion"] == "failure":
            print(f"Main is red: {workflow} failed ({finished[0]['html_url']}).")
            red = True
            if fixed_since(finished[0]["head_sha"]):
                restart_main_checks(f"{workflow} failed on {finished[0]['head_sha'][:7]}, and main has changed since")
    return red


def fixed_since(failed_sha):
    """Main has a real commit after the one that failed: a fix merged by hand, which starts no workflow.

    Commits marked [skip ci] (the release's own notes and strings) don't count, so a release that
    keeps failing on the same code isn't started again and again."""
    for commit in api("commits?sha=main&per_page=30"):
        if commit["sha"] == failed_sha:
            return False
        if "[skip ci]" not in commit["commit"]["message"]:
            return True
    return False


_RESTARTED = []


def restart_main_checks(why):
    """Start the checks on main again, once per run, unless one of them is already queued or running.

    Merges made by hand with the Actions token, or by a person, don't start them: main stayed red
    for ten hours after a fix-main PR (release 162, PR 193) because nothing ran on the fix."""
    if _RESTARTED:
        return
    _RESTARTED.append(why)
    for workflow in MAIN_CHECKS:
        for status in ("queued", "in_progress"):
            if api(f"actions/workflows/{workflow}/runs?branch=main&status={status}&per_page=1")["workflow_runs"]:
                print(f"Not restarting the checks on main: {workflow} is {status.replace('_', ' ')}.")
                return
    print(f"Restarting the checks on main: {why}.")
    for workflow in MAIN_CHECKS:
        act(f"Start {workflow} on main", f"actions/workflows/{workflow}/dispatches", "POST", ref="main")


def ci_pending(sha):
    """A CI run for this commit is queued or running, so starting another one would only queue twice."""
    runs = api(f"actions/workflows/ci.yml/runs?head_sha={sha}&per_page=20")["workflow_runs"]
    return any(run["status"] != "completed" for run in runs)


def release_waiting():
    """A nightly is waiting for a macOS runner: it comes first, so CI for pull requests waits."""
    for status in ("queued", "in_progress"):
        for run in api(f"actions/workflows/release.yml/runs?status={status}&per_page=5")["workflow_runs"]:
            jobs = api(f"actions/runs/{run['id']}/jobs")["jobs"]
            if any(job["name"] == "build" and job["status"] in ("queued", "waiting") for job in jobs) or not jobs:
                return True
    return False


_FILES = {}
# GitHub lists at most 3000 files of a pull request.
MAX_LISTED_FILES = 3000


def pr_files(number):
    """Every file the pull request changes, page by page (one page holds only 100)."""
    if number not in _FILES:
        files, page = [], 1
        while True:
            batch = api(f"pulls/{number}/files?per_page=100&page={page}") or []
            files += batch
            if len(batch) < 100:
                break
            page += 1
        _FILES[number] = files
    return _FILES[number]


HOLD_MINUTES = 20


def hold_minutes(sha):
    """How long this head has been testing, or None when it can't hold: a check already failed."""
    latest = latest_runs(check_runs(sha))
    if any(r["status"] == "completed" and r["conclusion"] not in OK | {"cancelled"} for r in latest.values()):
        return None
    started = [r["started_at"] for r in latest.values() if r.get("started_at")]
    if not started:
        return 0
    return minutes_since(min(started))


def minutes_since(stamp):
    """Minutes from a GitHub timestamp ("2026-12-17T11:26:24Z") to now."""
    return (datetime.now(timezone.utc) - datetime.fromisoformat(stamp.replace("Z", "+00:00"))).total_seconds() / 60


def files_of(number):
    """Every path the pull request touches, renames under both names."""
    return {name for f in pr_files(number) for name in names(f)}


def changes_mac(number):
    return any(is_mac_path(name) for f in pr_files(number) for name in names(f))


def names(f):
    """A renamed file counts under its old name too."""
    return [f["filename"]] + ([f["previous_filename"]] if f.get("previous_filename") else [])


def changes_update_trust(number, changed_files=None):
    """The pull request touches what decides which updates every Mac trusts. Fails closed: a file
    in scope whose diff GitHub doesn't show (too large, binary) counts as a change."""
    files = pr_files(number)
    if changed_files is not None and changed_files > len(files):
        return True  # More files than GitHub lists: some are unseen.
    for f in files:
        paths = names(f)
        if any(path in UPDATE_TRUST_FILES for path in paths):
            return True
        scoped = any(path.endswith(UPDATE_TRUST_SCOPED[:2]) or path.startswith(UPDATE_TRUST_SCOPED[2:]) for path in paths)
        patch = f.get("patch")
        if patch is None:
            if scoped or f.get("status") in ("renamed", "removed"):
                return True
            continue
        for line in patch.splitlines():
            if line[:1] not in "+-" or line.startswith(("+++", "---")):
                continue
            if any(word in line for word in UPDATE_TRUST_WORDS):
                return True
            if scoped and any(word in line.lower() for word in UPDATE_TRUST_SCOPED_WORDS):
                return True
    return False


def state(pr):
    """One of: conflict, update-trust, running, failed, untested, green."""
    number, sha = pr["number"], pr["head"]["sha"]
    full = api(f"pulls/{number}")
    if full["mergeable_state"] == "dirty":
        return "conflict"
    if changes_update_trust(number, full.get("changed_files")):
        return "update-trust"  # Changes the update key or feed: never merged by the bot.
    runs = checks(sha)
    if not runs or any(status != "completed" for _, status, _ in runs):
        return "running"
    if any(conclusion == "cancelled" for _, _, conclusion in runs):
        return "running" if ci_pending(sha) else "untested"  # A release took its macOS runner (release.yml cancels queued PR builds).
    if any(conclusion not in OK for _, _, conclusion in runs):
        return "failed"
    if changes_mac(number) and not any(name == MAC_CHECK and c == "success" for name, _, c in runs):
        if ci_pending(sha):
            return "running"  # The macOS job hasn't been created yet: it waits for the core tests.
        return "untested"  # Mac code changed but the macOS build never ran on this head.
    return "green"


GATE_MARK = "<!-- merge-bot-gate -->"


def git(*args, check=True):
    return subprocess.run(["git", *args], capture_output=True, text=True, check=check)


def touches_core(number):
    return any(name.startswith("Packages/BrowserCore/") for f in pr_files(number) for name in names(f))


# The checks run on a batch come from main as this run started, copied before any pull request
# is merged into the tree: code from a pull request never runs here with the bot's token.
TRUSTED = tempfile.mkdtemp(prefix="merge-bot-checks-")
for script in ("english-check.py", "privacy-check.py"):
    shutil.copy(os.path.join("scripts", script), TRUSTED)
# What the checks see of the environment: no token.
CHECK_ENV = {key: value for key, value in os.environ.items()
             if key not in ("GH_TOKEN", "GITHUB_TOKEN") and not key.startswith("ACTIONS_")}


SWIFTLINT = "ghcr.io/realm/swiftlint:0.65.1"  # the version ci.yml runs


def lint_errors():
    """SwiftLint's errors on the working tree, as (file, rule) pairs: line numbers move between PRs."""
    result = subprocess.run(["docker", "run", "--rm", "-v", f"{os.getcwd()}:/src", "-w", "/src", SWIFTLINT,
                             "swiftlint", "lint", "--strict", "--quiet", "--reporter", "xcode"],
                            capture_output=True, text=True)
    errors = set()
    for line in result.stdout.splitlines():
        match = re.match(r"^(\S+?):\d+(?::\d+)?: error: .*\((\w+)\)$", line.strip())
        if match:
            errors.add((match.group(1).removeprefix("/src/"), match.group(2)))
    return errors


def touches_swift(number):
    return any(name.endswith(".swift") or name == ".swiftlint.yml" for name in files_of(number))


def gate_checks(core):
    """Runs the cheap checks on the working tree. Returns the names of those that failed."""
    failed = set()
    for name, cmd in (("English check", ["python3", "-I", os.path.join(TRUSTED, "english-check.py")]),
                      ("Privacy check", ["python3", "-I", os.path.join(TRUSTED, "privacy-check.py"), os.getcwd()])):
        result = subprocess.run(cmd, capture_output=True, text=True, env=CHECK_ENV)
        if result.returncode != 0:
            print(f"  {name} failed:\n{(result.stdout + result.stderr)[-1500:]}")
            failed.add(name)
    if core:
        tree = os.getcwd()
        # Pull request code runs here, so it gets no network and no token (the checkout keeps none).
        result = subprocess.run(
            ["docker", "run", "--rm", "--network", "none", "-v", f"{tree}:/src", "-w", "/src/Packages/BrowserCore",
             "swift:6.1", "bash", "-c", "swift build --product koru && swift test --parallel"],
            capture_output=True, text=True, env=CHECK_ENV)
        if result.returncode != 0:
            print(f"  Core tests failed:\n{(result.stdout + result.stderr)[-3000:]}")
            failed.add("Core tests")
    return failed


def build_batch(candidates):
    """Merges candidates into a copy of main, oldest first, keeping those that merge cleanly and
    keep the cheap checks green. Returns (kept, dropped) where dropped maps PR number to a reason."""
    git("config", "user.name", "merge-bot")
    git("config", "user.email", "merge-bot@users.noreply.github.com")
    git("fetch", "--quiet", "origin", "main", *[pr["head"]["ref"] for pr in candidates])
    git("checkout", "--quiet", "-B", "merge-queue", "origin/main")
    kept, dropped = [], {}
    # A check main already fails doesn't hold anyone back (a fix-main PR may be the one fixing it).
    failing = gate_checks(core=False)
    mac_taken = False
    for pr in candidates:
        number = pr["number"]
        # Two pull requests can each build alone and break the Mac build together (#62 removed an
        # API that #74 called). This runner can't build the app, so a batch takes one Mac change:
        # its own macOS build is the build of main plus it. The rest go in the next run.
        mac = changes_mac(number)
        if mac and mac_taken:
            print(f"#{number} waits for the next run: this batch already has a Mac change.")
            continue
        if git("merge", "--quiet", "--no-edit", pr["head"]["sha"], check=False).returncode != 0:
            git("merge", "--abort", check=False)
            dropped[number] = "it conflicts with main or with an older pull request in this batch"
            continue
        now = gate_checks(core=False)
        if now - failing:
            git("reset", "--quiet", "--hard", "HEAD~1")
            dropped[number] = f"{', '.join(sorted(now - failing))} fails on top of main"
            continue
        failing = now
        mac_taken = mac_taken or mac
        kept.append(pr)
    if kept and any(touches_core(pr["number"]) for pr in kept):
        print("Core tests on the batch:")
        if gate_checks(core=True) - failing:
            # Find who breaks them: keep the oldest one that passes alone, try the rest next run.
            first, rest = kept[0], kept[1:]
            git("checkout", "--quiet", "-B", "merge-queue", "origin/main")
            git("merge", "--quiet", "--no-edit", first["head"]["sha"])
            if touches_core(first["number"]) and "Core tests" in gate_checks(core=True):
                dropped[first["number"]] = "the core tests fail on top of main"
                kept = []
            else:
                kept = [first]
            for pr in rest:
                print(f"#{pr['number']} waits for the next run (core tests failed on the batch).")
    # Two pull requests can each pass SwiftLint and fail it together: each adds a few lines to
    # the same function, and together they pass its length limit. Lint the batch as main will be.
    if kept and any(touches_swift(pr["number"]) for pr in kept):
        batch = git("rev-parse", "HEAD").stdout.strip()
        git("checkout", "--quiet", "--detach", "origin/main")
        before = lint_errors()
        git("checkout", "--quiet", batch)
        added = lint_errors() - before
        if added:
            print(f"SwiftLint on the batch adds: {sorted(added)}")
            first, rest = kept[0], kept[1:]
            git("checkout", "--quiet", "-B", "merge-queue", "origin/main")
            git("merge", "--quiet", "--no-edit", first["head"]["sha"])
            if lint_errors() - before:
                dropped[first["number"]] = "SwiftLint fails on top of main"
                kept = []
            else:
                kept = [first]
            for pr in rest:
                print(f"#{pr['number']} waits for the next run (SwiftLint failed on the batch).")
    return kept, dropped


NOW_ROWS = re.compile(r"^\s*(?:backlog\s+)?now rows?\s*:\s*([\d,#\s]+)$", re.IGNORECASE | re.MULTILINE)


def now_rows(body):
    """The Now table rows a pull request finishes, from a line like `Now rows: 3, 7` in its body."""
    match = NOW_ROWS.search(body or "")
    return sorted({int(n) for n in re.findall(r"\d+", match.group(1))}) if match else []


def mark_done(text, rows):
    """Sets the Status cell of these rows of BACKLOG.md's Now table to Done. Returns the new text."""
    out, in_now = [], False
    for line in text.splitlines(keepends=True):
        if line.startswith("## "):
            in_now = line.strip() == "## Now"
        cells = line.rstrip("\n").split("|")
        if in_now and len(cells) >= 6 and cells[1].strip().isdigit() and int(cells[1]) in rows:
            cells[-2] = " Done "
            line = "|".join(cells) + "\n"
        out.append(line)
    return "".join(out)


def finish_rows(pr):
    """After a merge, marks the backlog rows the pull request names as Done, so nobody edits them by hand."""
    rows = now_rows(pr.get("body"))
    if not rows:
        return
    current = api("contents/docs/BACKLOG.md?ref=main")
    text = base64.b64decode(current["content"]).decode()
    new = mark_done(text, rows)
    if new == text:
        return
    act(f"Mark Now rows {rows} Done for #{pr['number']}", "contents/docs/BACKLOG.md", "PUT",
        message=f"Backlog: Now rows {', '.join(map(str, rows))} done (#{pr['number']}) [skip ci]",
        content=base64.b64encode(new.encode()).decode(), sha=current["sha"], branch="main")


def explain(number, sha, reason, advice=None):
    """Tells the pull request once per head why it wasn't merged."""
    marker = f"{GATE_MARK} {sha}"
    comments = api(f"issues/{number}/comments?per_page=100")
    if any(marker in c["body"] for c in comments):
        return
    advice = advice or ("Merge main into this branch and fix it; CI on this branch didn't catch it "
                        "because it ran before main changed.")
    body = f"{marker}\nThe merge bot didn't merge this: {reason}. {advice}"
    act(f"Comment on #{number}: {reason}", f"issues/{number}/comments", "POST", body=body)


def main():
    if main_is_red():
        print("Not merging until main is green again. Fix-it PRs labeled `fix-main` still merge.")
        main_red = True
    else:
        main_red = False
    merged = 0
    candidates = []
    waiting = None
    # Every pull request whose CI is still running holds its files against newer ones: a newer
    # one that touches them waits, so merging it can't force the older one to merge main and run
    # CI again (PR 38 and PR 42 were green four or five times and lost the race every time). So
    # pull requests merge in the order they were opened. A hold ends when that CI finishes, when
    # one of its checks fails, or after HOLD_MINUTES. Each run logs "HOLD #n m min" for the metrics.
    holders = {}  # file -> the oldest pull request still testing that touches it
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
        if current in ("running", "untested"):
            # A red or stuck one never holds the queue: the hold ends when a check fails or after 20 min.
            age = hold_minutes(pr["head"]["sha"])
            if age is not None and age < HOLD_MINUTES:
                for name in files_of(number):
                    holders.setdefault(name, number)
                print(f"HOLD #{number} {age:.1f} min: newer pull requests that share its files wait.")
        if current == "green":
            blocking = sorted({holders[name] for name in files_of(number) if name in holders})
            if blocking:
                print(f"#{number} waits for #{', #'.join(map(str, blocking))}: older, still testing, same files.")
                continue
        if current == "untested":
            if waiting is None:
                waiting = release_waiting()
            if waiting:
                print(f"#{number}: CI waits until the nightly has its macOS runner.")
                continue
            act(f"Run CI with the macOS build on {ref}", "actions/workflows/ci.yml/dispatches", "POST", ref=ref)
        elif current == "green":
            if any(name.startswith(".github/workflows/") for name in files_of(number)):
                # GitHub doesn't let the Actions token merge a workflow change. Left in the batch it
                # took the batch's one Mac slot and failed, so no other Mac change ever merged.
                print(f"#{number} changes a workflow: the bot can't merge it, a person or agent does.")
                explain(number, pr["head"]["sha"], "it changes a file in .github/workflows/, which the "
                        "Actions token isn't allowed to merge", "It needs a merge by hand now that it's green.")
                continue
            candidates.append(pr)
    if candidates:
        kept, dropped = build_batch(candidates)
        for pr in candidates:
            if pr["number"] in dropped:
                print(f"#{pr['number']} held back: {dropped[pr['number']]}")
                explain(pr["number"], pr["head"]["sha"], dropped[pr["number"]])
        for pr in kept:
            number = pr["number"]
            try:
                act(f"Merge #{number}", f"pulls/{number}/merge", "PUT", merge_method="squash",
                    sha=pr["head"]["sha"], commit_title=f"{pr['title']} (#{number})")
                merged += 1
                try:
                    finish_rows(pr)
                except subprocess.CalledProcessError as error:
                    print(f"Couldn't mark #{number}'s backlog rows: {error.stderr.strip()}")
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
