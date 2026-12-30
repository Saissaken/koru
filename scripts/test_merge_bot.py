"""Tests for merge_bot.py's reading of check runs. Run from the repository root:

    python3 -I -m unittest discover -s scripts -p 'test_merge_bot.py'
"""
import importlib
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def load_bot():
    """merge_bot.py copies the checks it runs from scripts/ when imported, so it imports from the root."""
    os.environ.setdefault("GITHUB_REPOSITORY", "example/koru")
    os.environ["DRY_RUN"] = "1"
    sys.path.insert(0, os.path.join(ROOT, "scripts"))
    cwd = os.getcwd()
    os.chdir(ROOT)
    try:
        return importlib.import_module("merge_bot")
    finally:
        os.chdir(cwd)


bot = load_bot()


def run(number, name, conclusion="success"):
    return {"id": number, "name": name, "status": "completed", "conclusion": conclusion,
            "started_at": "2026-12-28T10:00:00Z"}


class FakeChecks:
    """GitHub's check-runs list, 100 a page, with total_count."""

    def __init__(self, runs):
        self.runs = runs
        self.pages = []

    def __call__(self, path, method="GET", **fields):
        assert path.startswith("commits/abc/check-runs?per_page=100"), path
        page = int(path.split("page=")[-1]) if "&page=" in path else 1
        self.pages.append(page)
        return {"total_count": len(self.runs), "check_runs": self.runs[(page - 1) * 100:page * 100]}


class CheckRunsTests(unittest.TestCase):
    def setUp(self):
        self.api = bot.api

    def tearDown(self):
        bot.api = self.api

    def test_a_failure_past_the_first_page_counts(self):
        # WF-1: 250 runs, the failed one on the third page.
        runs = [run(n, f"Smoke area {n}") for n in range(1, 250)] + [run(250, "Build app (macOS)", "failure")]
        bot.api = FakeChecks(runs)
        conclusions = {name: conclusion for name, _, conclusion in bot.checks("abc")}
        self.assertEqual(len(conclusions), 250)
        self.assertEqual(conclusions["Build app (macOS)"], "failure")
        self.assertEqual(bot.api.pages, [1, 2, 3])

    def test_a_later_rerun_on_another_page_still_replaces_the_failed_one(self):
        runs = [run(1, "Core tests", "failure")] + [run(n, f"Smoke area {n}") for n in range(2, 150)] + [run(150, "Core tests")]
        bot.api = FakeChecks(runs)
        conclusions = {name: conclusion for name, _, conclusion in bot.checks("abc")}
        self.assertEqual(conclusions["Core tests"], "success")

    def test_a_later_skipped_run_does_not_hide_a_green_build(self):
        # PR 440: a push to a claude/** branch adds a skipped macOS build after the real one.
        runs = [run(1, "Build app (macOS)"), run(2, "Build app (macOS)", "skipped"), run(3, "Core tests")]
        bot.api = FakeChecks(runs)
        conclusions = {name: conclusion for name, _, conclusion in bot.checks("abc")}
        self.assertEqual(conclusions["Build app (macOS)"], "success")

    def test_a_later_skipped_run_does_not_hide_a_failure_from_hold(self):
        runs = [run(1, "Build app (macOS)", "failure"), run(2, "Build app (macOS)", "skipped")]
        bot.api = FakeChecks(runs)
        self.assertIsNone(bot.hold_minutes("abc"))

    def test_the_hand_run_reporter_still_running_does_not_hold_a_green_head(self):
        reporter = run(2, "Report a run started by hand")
        reporter.update(status="in_progress", conclusion=None)
        bot.api = FakeChecks([run(1, "Build app (macOS)"), reporter])
        self.assertEqual([name for name, _, _ in bot.checks("abc")], ["Build app (macOS)"])

    def test_a_skipped_run_alone_still_counts(self):
        bot.api = FakeChecks([run(1, "Build app (macOS)", "skipped")])
        conclusions = {name: conclusion for name, _, conclusion in bot.checks("abc")}
        self.assertEqual(conclusions["Build app (macOS)"], "skipped")

    def test_hold_sees_a_failure_on_a_later_page(self):
        runs = [run(n, f"Smoke area {n}") for n in range(1, 120)] + [run(120, "Privacy check", "failure")]
        bot.api = FakeChecks(runs)
        self.assertIsNone(bot.hold_minutes("abc"))

    def test_exactly_one_full_page_reads_one_page(self):
        bot.api = FakeChecks([run(n, f"Check {n}") for n in range(1, 101)])
        self.assertEqual(len(bot.check_runs("abc")), 100)
        self.assertEqual(bot.api.pages, [1])

    def test_pages_stop_at_the_limit(self):
        class Endless(FakeChecks):
            def __call__(self, path, method="GET", **fields):
                super().__call__(path, method, **fields)
                return {"total_count": 10**6, "check_runs": [run(n, f"Check {n}") for n in range(100)]}

        bot.api = Endless([])
        bot.check_runs("abc")
        self.assertEqual(len(bot.api.pages), bot.MAX_CHECK_PAGES)


if __name__ == "__main__":
    unittest.main()
