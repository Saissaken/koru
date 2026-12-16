"""Tests for score.py: python3 -m unittest discover scripts/visibility"""
import json
import pathlib
import unittest

from score import Answer, changed, cites_us, compile_brands, mentions, summarize, wilson

ROOT = pathlib.Path(__file__).resolve().parents[2]
BRANDS = json.loads((ROOT / "growth/brands.json").read_text())
PATTERNS = compile_brands(BRANDS["brands"])


class Mentions(unittest.TestCase):
    def test_order_of_first_mention(self):
        text = "Try Zen Browser or Safari. Koru is newer; Safari again."
        self.assertEqual(mentions(text, PATTERNS), ["Zen", "Safari", "Koru"])

    def test_no_false_matches_inside_words(self):
        self.assertEqual(mentions("Chromium, a search arcade, the cutting edge, diagrams", PATTERNS), [])

    def test_names_with_suffixes(self):
        self.assertEqual(mentions("Arc browser, Microsoft Edge, Google Chrome", PATTERNS), ["Arc", "Edge", "Chrome"])

    def test_citations(self):
        urls = BRANDS["our_urls"]
        self.assertTrue(cites_us(["https://github.com/Saissaken/koru/releases"], urls))
        self.assertFalse(cites_us(["https://example.com/koru"], urls))


class Intervals(unittest.TestCase):
    def test_wilson_bounds(self):
        low, high = wilson(5, 10)
        self.assertAlmostEqual(low, 0.2366, places=3)
        self.assertAlmostEqual(high, 0.7634, places=3)
        self.assertEqual(wilson(0, 0), (0.0, 0.0))

    def test_change_needs_separate_intervals(self):
        self.assertFalse(changed({"low": 0.1, "high": 0.3}, {"low": 0.2, "high": 0.4}))
        self.assertTrue(changed({"low": 0.5, "high": 0.7}, {"low": 0.1, "high": 0.3}))


class Summary(unittest.TestCase):
    def test_branded_kept_apart(self):
        answers = [
            Answer("e", "p1", "privacy", False, 0, "Safari and Koru.", ["https://saissaken.github.io/koru/"]),
            Answer("e", "p1", "privacy", False, 1, "Safari and Brave."),
            Answer("e", "b1", "branded", True, 0, "Koru is a browser."),
            Answer("e", "p2", "privacy", False, 0, "", error="timeout"),
        ]
        s = summarize(answers, PATTERNS, "Koru", BRANDS["our_urls"])
        self.assertEqual(s["errors"], 1)
        self.assertEqual(s["unbranded"]["mention"]["rate"], 0.5)
        self.assertEqual(s["unbranded"]["citation"]["rate"], 0.5)
        self.assertEqual(s["unbranded"]["median_position"], 2)
        self.assertEqual(s["unbranded"]["share_of_voice"], 0.25)
        self.assertEqual(s["branded"]["mention"]["n"], 1)


if __name__ == "__main__":
    unittest.main()
