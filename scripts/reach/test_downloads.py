import unittest

import downloads


def release(tag, prerelease=True, draft=False, **counts):
    names = {"dmg": "Koru.dmg", "zip": "Koru.zip", "sha": "Koru.zip.sha256"}
    return {"tag_name": tag, "prerelease": prerelease, "draft": draft,
            "assets": [{"name": names[kind], "download_count": n} for kind, n in counts.items()]}


class DownloadsTests(unittest.TestCase):
    def test_counts_only_the_downloads_people_open(self):
        builds = downloads.totals([release("v2", dmg=3, zip=4, sha=9), release("v3", draft=True, zip=1), release("feed")])
        self.assertEqual(builds, {"v2": {"stable": False, "dmg": 3, "zip": 4}})

    def test_new_fetches_by_channel(self):
        before = downloads.totals([release("v1", prerelease=False, zip=100), release("v2", dmg=1, zip=1)])
        now = downloads.totals([release("v1", prerelease=False, zip=110), release("v2", dmg=5, zip=1), release("v3", dmg=1)])
        self.assertEqual(downloads.new_since(before, now),
                         {"dmg": {"stable": 0, "nightly": 5}, "zip": {"stable": 10, "nightly": 0}})

    def test_deleted_release_and_replaced_file_never_go_negative(self):
        before = downloads.totals([release("v1", zip=50), release("v2", dmg=40)])
        now = downloads.totals([release("v2", dmg=2)])
        self.assertEqual(downloads.new_since(before, now)["dmg"]["nightly"], 2)
        self.assertEqual(downloads.new_since(before, now)["zip"]["nightly"], 0)

    def test_a_second_run_the_same_day_replaces_the_line(self):
        first = downloads.record([], {"v1": {"stable": True, "zip": 1}}, "2026-12-27")
        second = downloads.record(first, {"v1": {"stable": True, "zip": 4}}, "2026-12-28")
        again = downloads.record(second, {"v1": {"stable": True, "zip": 6}}, "2026-12-28")
        self.assertEqual([line["date"] for line in again], ["2026-12-27", "2026-12-28"])
        self.assertEqual(again[-1]["new"]["zip"]["stable"], 5)
        self.assertIn("| 2026-12-28 | 0 | 0 | 5 | 0 |", downloads.report(again))


if __name__ == "__main__":
    unittest.main()
