#!/usr/bin/env python3
"""Koru's architecture score: the measurable parts of "is this codebase still AAA".

Each check is a number, compared with benchmarks/architecture.json (main's reviewed values):

  layering      imports that cross the module rules in docs/ARCHITECTURE.md      must be 0
  todos         TODO/FIXME/XXX/HACK without an issue (#123, a URL, or AR-xx)     must be 0
  undocumented  public types and functions without a /// comment                may not grow
  coverage      BrowserCore line coverage on Linux (needs --coverage)            may not drop
  duplication   duplicated Swift lines, % (jscpd's JSON report, --jscpd)         may not grow
  big_files     Swift files over 500 lines (SwiftLint caps each one)             may not grow

The score (0 to 100) sums them with fixed weights, so one number shows the trend; the gate is
each check against its baseline. Baselines only tighten: a pull request that loosens one fails
(--base compares with the base branch). Tighten them with `--write-baseline` when a change
improves them, or at the architecture review (docs/ARCHITECTURE_REVIEW.md).

Usage:
  architecture_score.py [--coverage codecov.json] [--jscpd jscpd-report.json]
                        [--base origin/main] [--summary out.md] [--write-baseline]
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASELINE = ROOT / "benchmarks" / "architecture.json"

# Module rules (docs/ARCHITECTURE.md): what each Koru module may import from the others.
CORE = "Packages/BrowserCore/Sources/BrowserCore"
KORU_MODULES = {"BrowserCore", "WebEngine", "FeatureKit", "BrowserUI", "CommandLineSupport",
                "AdBlock", "CookieBanners", "DarkPages"}
FEATURES = {"AdBlock", "CookieBanners", "DarkPages"}
ALLOWED = {
    "BrowserCore": {"Foundation"},  # Foundation only, so it builds and is tested on Linux
    "WebEngine": {"BrowserCore"},
    "FeatureKit": {"BrowserCore"},
    "CommandLineSupport": {"BrowserCore"},
    "BrowserUI": {"BrowserCore", "WebEngine", "FeatureKit"},
    **{feature: {"BrowserCore", "FeatureKit"} for feature in FEATURES},
}

WEIGHTS = {"layering": 20, "todos": 10, "docs": 20, "coverage": 25, "duplication": 15, "big_files": 10}
# Lower is better for these; higher is better for docs and coverage.
LOWER_IS_BETTER = {"layering", "todos", "undocumented", "duplication", "big_files"}
BIG_FILE = 500

IMPORT = re.compile(r"^\s*(?:@[\w()]+\s+)*import\s+(?:(?:struct|class|enum|protocol|func|var|typealias)\s+)?(\w+)", re.M)
TODO = re.compile(r"\b(TODO|FIXME|XXX|HACK)\b")
TRACKED = re.compile(r"#\d+|https?://|\bAR-\d+\b")
PUBLIC = re.compile(r"^\s*(?:@[\w().:, ]+\s+)*(?:(?:final|nonisolated|override|static|class|mutating|indirect|required|convenience)\s+)*"
                    r"(?:public|open)\s+(?:(?:final|static|class|nonisolated|override|mutating|private\(set\)|internal\(set\))\s+)*"
                    r"(?:func|init|struct|class|enum|protocol|typealias|subscript|actor)\b")


def swift_files(root, *folders):
    for folder in folders:
        for path in sorted((root / folder).rglob("*.swift")):
            if ".build" not in path.parts:
                yield path


def module_of(root, path):
    parts = path.relative_to(root).parts
    if parts[:2] == ("Packages", "BrowserCore") and parts[2] == "Sources":
        return parts[3] if parts[3] == "BrowserCore" else None  # the koru CLI and koru-bench are tools
    if parts[:3] == ("Packages", "BrowserKit", "Sources"):
        return parts[3]
    return None


def layering(root):
    problems = []
    for path in swift_files(root, "Packages/BrowserCore/Sources", "Packages/BrowserKit/Sources"):
        module = module_of(root, path)
        if module not in ALLOWED:
            continue
        for name in IMPORT.findall(path.read_text(encoding="utf-8")):
            rel = path.relative_to(root)
            if module == "BrowserCore" and name != "Foundation":
                problems.append(f"{rel}: BrowserCore imports {name} (Foundation only)")
            elif name in KORU_MODULES and name != module and name not in ALLOWED[module]:
                problems.append(f"{rel}: {module} imports {name}")
    return problems


def todos(root):
    problems = []
    tracked_files = subprocess.run(["git", "ls-files"], cwd=root, check=True, capture_output=True, text=True).stdout.split()
    for name in tracked_files:
        if not name.endswith((".swift", ".py", ".sh", ".yml", ".yaml", ".mjs", ".ts")) or "/Resources/" in name:
            continue
        if name == "scripts/architecture_score.py":
            continue
        for number, line in enumerate((root / name).read_text(encoding="utf-8", errors="replace").splitlines(), 1):
            if TODO.search(line) and not TRACKED.search(line):
                problems.append(f"{name}:{number}: {line.strip()[:100]}")
    return problems


def doc_coverage(root):
    """Public declarations in the library modules (not tests, not tools) with a /// comment."""
    total = documented = 0
    missing = []
    for path in swift_files(root, CORE, "Packages/BrowserKit/Sources"):
        if module_of(root, path) not in ALLOWED:
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        for index, line in enumerate(lines):
            if not PUBLIC.match(line):
                continue
            # Members a protocol requires are documented where the protocol is; stored properties
            # are left out on purpose, since most say what they are in their name and type.
            if re.search(r"\b(?:func\s+(?:hash|encode|run|install|attach)\(|init\(from decoder|init\(\)\s*\{\s*\})", line):
                continue
            total += 1
            above = index - 1
            while above >= 0 and lines[above].strip().startswith("@"):
                above -= 1
            if above >= 0 and lines[above].strip().startswith(("///", "*/")):
                documented += 1
            else:
                missing.append(f"{path.relative_to(root)}:{index + 1}")
    return (documented / total * 100 if total else 100.0), missing


def line_coverage(codecov):
    """BrowserCore's line coverage from SwiftPM's codecov JSON (llvm-cov export)."""
    data = json.loads(Path(codecov).read_text(encoding="utf-8"))
    covered = count = 0
    for export in data.get("data", []):
        for entry in export.get("files", []):
            if "/Sources/BrowserCore/" not in entry.get("filename", ""):
                continue
            lines = entry["summary"]["lines"]
            covered += lines["covered"]
            count += lines["count"]
    return covered / count * 100 if count else None


def duplication(report):
    data = json.loads(Path(report).read_text(encoding="utf-8"))
    total = data.get("statistics", {}).get("total", {})
    return float(total.get("percentage", 0.0))


def sizes(root):
    lengths = [(sum(1 for _ in path.open(encoding="utf-8")), path) for path in swift_files(root, "Packages", "App")]
    big = [(n, p) for n, p in lengths if n > BIG_FILE]
    return len(big), [f"{p.relative_to(root)} ({n})" for n, p in sorted(big, reverse=True)]


def score(values):
    parts = {
        "layering": 1.0 if values["layering"] == 0 else 0.0,
        "todos": max(0.0, 1 - values["todos"] / 10),
        "docs": values["docs"] / 100,
        "coverage": min(1.0, values["coverage"] / 90) if values.get("coverage") is not None else None,
        "duplication": max(0.0, 1 - values["duplication"] / 3) if values.get("duplication") is not None else None,
        "big_files": max(0.0, 1 - values["big_files"] / 20),
    }
    known = {k: v for k, v in parts.items() if v is not None}
    weight = sum(WEIGHTS[k] for k in known)
    return round(sum(WEIGHTS[k] * v for k, v in known.items()) / weight * 100, 1)


def load_baseline(text):
    return json.loads(text)["metrics"] if text else {}


def base_baseline(ref):
    try:
        return subprocess.run(["git", "show", f"{ref}:benchmarks/architecture.json"], cwd=ROOT,
                              check=True, capture_output=True, text=True).stdout
    except subprocess.CalledProcessError:
        return ""


def worse(name, value, limit, slack):
    if value is None or limit is None:
        return False
    return value > limit + slack if name in LOWER_IS_BETTER else value < limit - slack


def static_checks(root):
    """The checks that read only the source tree, so they can run on the base branch too."""
    layer_problems = layering(root)
    todo_problems = todos(root)
    docs, undocumented = doc_coverage(root)
    big, big_list = sizes(root)
    values = {
        "layering": len(layer_problems),
        "todos": len(todo_problems),
        "docs": round(docs, 1),
        "undocumented": len(undocumented),
        "big_files": big,
    }
    details = {"layering": layer_problems, "todos": todo_problems, "undocumented": undocumented, "big_files": big_list}
    return values, details


def base_tree(ref):
    """The base branch checked out next to this one, to compare a pull request with what it changes."""
    folder = Path(tempfile.mkdtemp(prefix="koru-base-"))
    subprocess.run(["git", "worktree", "add", "--detach", str(folder), ref], cwd=ROOT, check=True, capture_output=True)
    return folder


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--coverage", help="SwiftPM's codecov JSON for BrowserCore")
    parser.add_argument("--jscpd", help="jscpd's JSON report")
    parser.add_argument("--base", help="base branch: a pull request may not make a check worse than it")
    parser.add_argument("--summary", help="append the report here (GITHUB_STEP_SUMMARY)")
    parser.add_argument("--write-baseline", action="store_true", help="store values that improved")
    args = parser.parse_args()

    values, details = static_checks(ROOT)
    values["coverage"] = round(line_coverage(args.coverage), 1) if args.coverage else None
    values["duplication"] = round(duplication(args.jscpd), 2) if args.jscpd else None
    values["score"] = score(values)

    stored = json.loads(BASELINE.read_text(encoding="utf-8")) if BASELINE.exists() else {"metrics": {}, "slack": {}}
    baseline, slack = stored["metrics"], stored.get("slack", {})
    failures = [f"{name}: {problem}" for name in ("layering", "todos") for problem in details[name]]

    # Source checks compare with the base branch itself, so work merged meanwhile never fails a
    # pull request; coverage and duplication, which need a build or a report, use the baseline.
    reference = dict(baseline)
    if args.base:
        tree = base_tree(args.base)
        try:
            reference.update(static_checks(tree)[0])
        finally:
            subprocess.run(["git", "worktree", "remove", "--force", str(tree)], cwd=ROOT, capture_output=True)
        before = load_baseline(base_baseline(args.base))
        for name, limit in before.items():
            if name not in ("score", "docs") and worse(name, baseline.get(name), limit, 0):
                failures.append(f"benchmarks/architecture.json loosens {name}: {limit} → {baseline.get(name)}. Baselines only tighten.")
    for name in ("undocumented", "big_files", "coverage", "duplication"):
        if worse(name, values[name], reference.get(name), slack.get(name, 0)):
            failures.append(f"{name} got worse: {values[name]}, was {reference.get(name)}")

    rows = ["| Check | Now | Before | Baseline |", "|---|---|---|---|"]
    for name, value in values.items():
        rows.append(f"| {name} | {'–' if value is None else value} | {reference.get(name, '–')} | {baseline.get(name, '–')} |")
    report = [f"## Architecture score: {values['score']} / 100", "", *rows, ""]
    if details["big_files"]:
        report += [f"Files over {BIG_FILE} lines: " + ", ".join(details["big_files"][:8]), ""]
    if details["undocumented"]:
        report += [f"Public types and functions without a /// comment ({len(details['undocumented'])}), first ones: "
                   + ", ".join(details["undocumented"][:10]), ""]
    if failures:
        report += ["**Failing:**", *[f"- {failure}" for failure in failures], ""]
    text = "\n".join(report)
    print(text)
    if args.summary:
        with open(args.summary, "a", encoding="utf-8") as out:
            out.write(text + "\n")

    if args.write_baseline:
        improved = dict(baseline)
        for name, value in values.items():
            if value is not None and (name in ("score", "docs") or name not in improved or not worse(name, improved[name], value, 0)):
                improved[name] = value
        stored["metrics"] = improved
        BASELINE.write_text(json.dumps(stored, indent=2, sort_keys=True) + "\n", encoding="utf-8")
        print(f"Wrote {BASELINE.relative_to(ROOT)} (only tighter values).")
    if os.environ.get("GITHUB_ACTIONS"):
        for failure in failures:
            print(f"::error::{failure}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
