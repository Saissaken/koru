#!/usr/bin/env python3
"""Koru's scorecard: every objective in scripts/scorecard/objectives.json, measured the same way
each week, scored 0 to 100. See docs/SCORECARD.md.

Collects raw values from the repo (benchmarks/*.json, docs/audits, String Catalogs,
scripts/privacy-check.py), the GitHub API (needs `gh` and GH_TOKEN), the website report from
site.mjs, the website's layout and SEO checks, the weekly AI visibility history and OpenSSF
Scorecard's JSON. A source that is missing leaves its metric "not measured":
it never counts as zero or as full marks.

Usage:
  score.py [--site site.json] [--layout layout.json] [--seo seo.json] [--visibility history.jsonl]
           [--ossf ossf.json] [--search search.json]
           [--history history.jsonl] [--out latest.json] [--markdown latest.md] [--no-github]
"""
import argparse
import datetime
import glob
import json
import math
import os
import re
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OBJECTIVES = Path(__file__).resolve().parent / "objectives.json"
REPO = os.environ.get("GITHUB_REPOSITORY", "Saissaken/koru")
NOW = datetime.datetime.now(datetime.timezone.utc)
BOTS = re.compile(r"\[bot\]$|^dependabot|^github-actions")


def parse_time(text):
    return datetime.datetime.fromisoformat(text.replace("Z", "+00:00"))


def gh(path):
    url = f"repos/{REPO}/{path}".rstrip("/")
    out = subprocess.run(["gh", "api", url], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def read_json(path):
    path = Path(path)
    return json.loads(path.read_text()) if path.exists() else None


# --- Sources: each returns {metric id: raw value}. Errors leave metrics out, with a note. ---


def from_repo():
    values = {}
    browsers = read_json(ROOT / "benchmarks/browsers.json")
    if browsers and not browsers.get("quick"):
        by_id = {b["id"]: b["results"] for b in browsers.get("browsers", [])}
        koru, safari = by_id.get("koru", {}), by_id.get("safari", {})
        for metric, suite, field in [("perf.speedometer", "speedometer", "score"),
                                     ("perf.jetstream", "jetstream", "score"),
                                     ("perf.motionmark", "motionmark", "score"),
                                     ("perf.memory40", "memory", "totalMB")]:
            mine, theirs = koru.get(suite, {}).get(field), safari.get(suite, {}).get(field)
            if mine and theirs:
                values[metric] = round(100 * mine / theirs, 1)

    app = (read_json(ROOT / "benchmarks/app-macos.json") or {}).get("metrics", {})
    for metric, key in [("perf.launch", "app.launch.toInteractive"),
                        ("perf.keystroke", "app.commandBar.keystroke"),
                        ("perf.openURL", "app.commandBar.openURL.toLoaded"),
                        ("perf.tabSwitch", "app.tab.switch"),
                        ("perf.memoryLaunch", "app.memory.launch")]:
        if key in app:
            values[metric] = app[key]["median"]

    architecture = read_json(ROOT / "benchmarks/architecture.json")
    if architecture:
        values["quality.architecture"] = architecture["metrics"]["score"]

    ui = ROOT / "docs/audits/UI_SCORECARD.md"
    if ui.exists():
        scores = [int(m[1]) for m in re.finditer(r"^\|[^|\n]+\|[^|\n]+\| (\d+) \|", ui.read_text(), re.M)]
        if scores:
            values["a11y.ui"] = round(statistics.mean(scores), 2)

    total = translated = 0
    for catalog in glob.glob(str(ROOT / "**/*.xcstrings"), recursive=True):
        data = json.loads(Path(catalog).read_text())
        languages = set()
        for entry in data.get("strings", {}).values():
            languages |= set(entry.get("localizations", {}))
        languages.discard(data.get("sourceLanguage", "en"))
        for entry in data.get("strings", {}).values():
            if entry.get("shouldTranslate") is False:
                continue
            for language in languages:
                total += 1
                unit = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
                translated += unit.get("state") == "translated"
    if total:
        values["a11y.translated"] = round(100 * translated / total, 1)

    check = subprocess.run([sys.executable, str(ROOT / "scripts/privacy-check.py")], cwd=ROOT,
                           capture_output=True, text=True)
    values["privacy.check"] = int(check.returncode == 0)
    return values


def from_site(report):
    values = {}
    pages = report["pages"]
    lighthouse = [p["lighthouse"] for p in pages.values() if p.get("lighthouse")]

    def worst(mode, category):
        return min(l[mode][category] for l in lighthouse)

    if lighthouse:
        values["web.perfMobile"] = worst("mobile", "performance")
        values["web.perfDesktop"] = worst("desktop", "performance")
        values["web.bestPractices"] = min(worst("mobile", "best-practices"), worst("desktop", "best-practices"))
        values["a11y.siteLighthouse"] = min(worst("mobile", "accessibility"), worst("desktop", "accessibility"))
        values["seo.lighthouse"] = min(worst("mobile", "seo"), worst("desktop", "seo"))
    screens = [v for p in pages.values() for v in p["viewports"].values()]
    values["web.smallText"] = sum(p["viewports"]["iphone"]["smallText"] > 0 for p in pages.values())
    values["web.errors"] = sum(s["errors"] for s in screens) + len(report["site"]["failed_requests"])
    values["a11y.siteAxe"] = sum(v["nodes"] for p in pages.values() for screen in p["axe"].values()
                                 for v in screen if v["impact"] in ("serious", "critical"))
    values["privacy.siteThirdParty"] = len(report["site"]["third_party"])
    values["seo.robots"] = int(report["site"]["robots"])
    return values


def from_github():
    values = {}
    week = NOW - datetime.timedelta(days=7)

    runs = gh("actions/workflows/ci.yml/runs?branch=main&status=completed&per_page=100")["workflow_runs"]
    recent = [r for r in runs if parse_time(r["created_at"]) > week and r["conclusion"] in ("success", "failure")]
    if recent:
        values["quality.mainGreen"] = round(100 * sum(r["conclusion"] == "success" for r in recent) / len(recent), 1)
    prs = gh("actions/workflows/ci.yml/runs?event=pull_request&status=completed&per_page=100")["workflow_runs"]
    minutes = [(parse_time(r["updated_at"]) - parse_time(r["run_started_at"])).total_seconds() / 60
               for r in prs if parse_time(r["created_at"]) > week and r["conclusion"] == "success"]
    if minutes:
        values["delivery.ciMinutes"] = round(statistics.median(minutes), 1)
    security = gh("actions/workflows/security.yml/runs?branch=main&status=completed&per_page=1")["workflow_runs"]
    if security:
        values["security.secrets"] = int(security[0]["conclusion"] == "success")

    merged = []
    for page in range(1, 4):
        batch = gh(f"pulls?state=closed&sort=updated&direction=desc&per_page=100&page={page}")
        merged += [p for p in batch if p["merged_at"] and parse_time(p["merged_at"]) > week]
        if len(batch) < 100:
            break
    if merged:
        values["delivery.openToMerge"] = round(statistics.median(
            (parse_time(p["merged_at"]) - parse_time(p["created_at"])).total_seconds() / 60 for p in merged))
    open_prs = gh("pulls?state=open&per_page=100")
    values["delivery.stalePRs"] = sum(not p["draft"] and NOW - parse_time(p["created_at"]) > datetime.timedelta(hours=2)
                                      for p in open_prs)

    repo = gh("")
    values["community.stars"] = repo["stargazers_count"]
    releases = gh("releases?per_page=20")
    values["community.downloads"] = sum(a["download_count"] for r in releases for a in r["assets"])
    values["delivery.nightlies"] = sum(bool(r["published_at"]) and parse_time(r["published_at"]) > week
                                       for r in gh("releases?per_page=100"))
    contributors = gh("contributors?per_page=100")
    values["community.contributors"] = sum(not BOTS.search(c["login"]) for c in contributors)
    month = NOW - datetime.timedelta(days=30)
    waits = []
    for issue in gh(f"issues?state=all&since={month.isoformat()}&per_page=100"):
        if "pull_request" in issue or BOTS.search(issue["user"]["login"]) or parse_time(issue["created_at"]) < month:
            continue
        comments = gh(f"issues/{issue['number']}/comments?per_page=20")
        replies = [c for c in comments if c["user"]["login"] != issue["user"]["login"] and not BOTS.search(c["user"]["login"])]
        end = parse_time(replies[0]["created_at"]) if replies else NOW
        waits.append((end - parse_time(issue["created_at"])).total_seconds() / 3600)
    if waits:
        values["community.firstResponse"] = round(statistics.median(waits), 1)

    try:
        alerts = gh("code-scanning/alerts?state=open&per_page=100")
        values["security.codeScanning"] = len(alerts)
    except subprocess.CalledProcessError:
        pass  # the token can't read alerts: not measured
    return values


def from_layout(report):
    """website/scripts/layout-check.mjs --json"""
    return {"web.fits": round(100 * (report["screens"] - report["failing"]) / report["screens"], 1)}


def from_seo(report):
    """website/scripts/seo-check.mjs --json"""
    return {"seo.check": report["score"],
            "web.brokenLinks": report["byCheck"].get("internal-links", {}).get("failed", 0)}


def from_visibility(path):
    """The latest line of visibility/history.jsonl (scripts/visibility, growth/README.md)."""
    lines = Path(path).read_text().splitlines()
    summary = json.loads(lines[-1])["summary"] if lines else {}
    unbranded = summary.get("unbranded", {})
    if not unbranded.get("mention", {}).get("n"):
        raise ValueError("no answers yet (no engine keys)")
    return {"seo.aiMention": round(100 * unbranded["mention"]["rate"], 1),
            "seo.aiCitation": round(100 * unbranded["citation"]["rate"], 1)}


def from_ossf(report):
    return {"security.openssf": report["score"]}


def from_search(report):
    return {"seo.searchClicks": report["clicks"]}


# --- Scoring ---


def score(metric, value):
    floor, target = metric["floor"], metric["target"]
    if metric.get("scale") == "log":
        value, floor, target = (math.log10(1 + max(v, 0)) for v in (value, floor, target))
    fraction = (value - floor) / (target - floor)
    return round(100 * min(1, max(0, fraction)), 1)


def card(values, notes):
    objectives = json.loads(OBJECTIVES.read_text())
    metrics = []
    for metric in objectives["metrics"]:
        value = values.get(metric["id"])
        metrics.append({**metric, "value": value, "score": None if value is None else score(metric, value)})
    areas = {}
    for area, title in objectives["areas"].items():
        measured = [m for m in metrics if m["area"] == area and m["score"] is not None]
        weight = sum(m.get("weight", 1) for m in measured)
        areas[area] = {"title": title,
                       "score": round(sum(m["score"] * m.get("weight", 1) for m in measured) / weight, 1) if weight else None,
                       "measured": len(measured),
                       "metrics": sum(m["area"] == area for m in metrics)}
    scored = [a["score"] for a in areas.values() if a["score"] is not None]
    return {"version": objectives["version"], "date": NOW.isoformat(timespec="seconds"),
            "commit": os.environ.get("GITHUB_SHA", ""),
            "score": round(statistics.mean(scored), 1) if scored else None,
            "areas": areas, "metrics": metrics, "notes": notes}


def chase(result, count=5):
    """The metrics that would add the most to the total if they reached their target."""
    areas = result["areas"]
    gains = []
    for m in result["metrics"]:
        if m["score"] is None or m["score"] >= 100:
            continue
        area = [x for x in result["metrics"] if x["area"] == m["area"] and x["score"] is not None]
        share = m.get("weight", 1) / sum(x.get("weight", 1) for x in area) / max(1, sum(a["score"] is not None for a in areas.values()))
        gains.append((round((100 - m["score"]) * share, 1), m))
    return sorted(gains, key=lambda g: -g[0])[:count]


def fmt(value, unit):
    if value is None:
        return "not measured"
    if unit == "pass":
        return "yes" if value else "no"
    text = f"{value:,.1f}".rstrip("0").rstrip(".") if isinstance(value, float) else f"{value:,}"
    return f"{text} {unit}".strip() if unit not in ("%", "/100", "/10") else f"{text}{unit}"


def markdown(result, previous):
    def delta(new, old):
        if new is None or old is None:
            return ""
        change = round(new - old, 1)
        return f" ({'+' if change >= 0 else ''}{change:g})" if change else ""

    before = {m["id"]: m["score"] for m in (previous or {}).get("metrics", [])}
    old_areas = (previous or {}).get("areas", {})
    lines = [f"# Koru scorecard, {result['date'][:10]}", "",
             f"**Total: {result['score']}/100**{delta(result['score'], (previous or {}).get('score'))}"
             " (mean of the areas; each area is the weighted mean of its measured metrics).", "",
             "| Area | Score | Measured |", "|---|---:|---:|"]
    for key, a in result["areas"].items():
        shown = "—" if a["score"] is None else f"{a['score']}{delta(a['score'], old_areas.get(key, {}).get('score'))}"
        lines.append(f"| {a['title']} | {shown} | {a['measured']} of {a['metrics']} |")
    lines += ["", "## Chase next", "", "Biggest gain in the total if it reached its target:", ""]
    for gain, m in chase(result):
        lines.append(f"1. **{m['name']}**: {fmt(m['value'], m['unit'])}, target {fmt(m['target'], m['unit'])} (+{gain} total)")
    for key, a in result["areas"].items():
        lines += ["", f"## {a['title']}", "", "| Metric | Value | Target | Score |", "|---|---:|---:|---:|"]
        for m in (m for m in result["metrics"] if m["area"] == key):
            shown = "—" if m["score"] is None else f"{m['score']:g}{delta(m['score'], before.get(m['id']))}"
            lines.append(f"| {m['name']} | {fmt(m['value'], m['unit'])} | {fmt(m['target'], m['unit'])} | {shown} |")
    if result["notes"]:
        lines += ["", "## Not measured this time", ""] + [f"- {n}" for n in result["notes"]]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--site")
    parser.add_argument("--layout")
    parser.add_argument("--seo")
    parser.add_argument("--visibility")
    parser.add_argument("--ossf")
    parser.add_argument("--search")
    parser.add_argument("--history", help="JSON Lines, one result a week; the new one is appended")
    parser.add_argument("--out")
    parser.add_argument("--markdown")
    parser.add_argument("--no-github", action="store_true")
    args = parser.parse_args()

    values, notes = {}, []
    sources = [("repo", from_repo, None)]
    for name, function, path in [("live website", from_site, args.site), ("layout check", from_layout, args.layout),
                                 ("SEO check", from_seo, args.seo), ("OpenSSF Scorecard", from_ossf, args.ossf),
                                 ("Search Console", from_search, args.search)]:
        if path and Path(path).exists() and Path(path).stat().st_size:
            sources.append((name, lambda f=function, p=path: f(read_json(p)), None))
        else:
            notes.append(f"{name}: no report")
    if args.visibility and Path(args.visibility).exists():
        sources.append(("AI visibility", from_visibility, args.visibility))
    else:
        notes.append("AI visibility: no history")
    if not args.no_github:
        sources.append(("GitHub", from_github, None))
    for name, function, data in sources:
        try:
            values.update(function(data) if data is not None else function())
        except Exception as error:  # one broken source must not hide the others
            notes.append(f"{name}: {type(error).__name__}: {error}")

    result = card(values, notes)
    previous = None
    if args.history and Path(args.history).exists():
        lines = Path(args.history).read_text().splitlines()
        previous = json.loads(lines[-1]) if lines else None
    text = markdown(result, previous)
    if args.history:
        with open(args.history, "a", encoding="utf-8") as f:
            f.write(json.dumps(result, ensure_ascii=False) + "\n")
    if args.out:
        Path(args.out).write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    if args.markdown:
        Path(args.markdown).write_text(text)
    print(text)


if __name__ == "__main__":
    main()
