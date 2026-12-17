#!/usr/bin/env python3
"""One table from the speed-bisect jobs (.github/workflows/speed-bisect.yml).

    bisect_summary.py DIR      reads DIR/bisect-<variant>@<round>.json, prints Markdown

Each report holds Safari then Koru on the same runner. The ratio Koru/Safari cancels out how fast
that runner was; a variant's ratio is the median of its rounds, with the lowest and highest.
"Gain" is how much of Safari's score that variant wins back over Koru as shipped (variant
"none"). Standard library only.
"""
import json
import pathlib
import statistics
import sys


def score(report, browser_id):
    for entry in report.get("browsers", []):
        if entry.get("id") == browser_id:
            value = entry.get("results", {}).get("speedometer", {}).get("score")
            return value if isinstance(value, (int, float)) else None
    return None


def rows(folder):
    """variant → (median Safari, median Koru, median ratio, lowest ratio, highest ratio)."""
    rounds = {}
    for path in sorted(pathlib.Path(folder).glob("bisect-*.json")):
        variant = path.stem[len("bisect-"):].split("@", 1)[0]
        report = json.loads(path.read_text())
        rounds.setdefault(variant, []).append((score(report, "safari"), score(report, "koru")))
    found = {}
    for variant, pairs in rounds.items():
        median = lambda values: statistics.median(values) if values else None
        ratios = [k / s for s, k in pairs if s and k]
        found[variant] = (median([s for s, _ in pairs if s]), median([k for _, k in pairs if k]), median(ratios),
                          min(ratios, default=None), max(ratios, default=None))
    return found


def table(found):
    base = found.get("none", (None, None, None))[2]
    lines = ["| Scripts left out | Safari | Koru | Koru / Safari | Range | Gain over shipped |",
             "|---|---:|---:|---:|---:|---:|"]
    order = sorted(found, key=lambda v: (v != "none", v != "all", -(found[v][2] or 0)))
    for variant in order:
        safari, koru, ratio, low, high = found[variant]
        gain = f"{(ratio - base) * 100:+.1f} pts" if ratio is not None and base is not None and variant != "none" else ""
        cell = lambda x, f: f.format(x) if x is not None else "failed"
        lines.append(f"| {variant} | {cell(safari, '{:.2f}')} | {cell(koru, '{:.2f}')} | "
                     f"{cell(ratio and ratio * 100, '{:.0f}%')} | "
                     f"{f'{low * 100:.0f} to {high * 100:.0f}%' if low is not None else ''} | {gain} |")
    return "\n".join(lines)


def controls(folder):
    """Other browsers run next to Safari ("Speed controls"): browser → median ratio to Safari."""
    ratios = {}
    for path in sorted(pathlib.Path(folder).glob("bisect-*.json")):
        report = json.loads(path.read_text())
        safari = score(report, "safari")
        for entry in report.get("browsers", []):
            other = score(report, entry.get("id"))
            if entry.get("id") not in ("safari", "koru") and safari and other:
                ratios.setdefault(entry.get("name", entry["id"]), []).append(other / safari)
    if not ratios:
        return ""
    lines = ["", "Other WebKit browsers on the same runners, as a share of Safari (all rounds):", "",
             "| Browser | Share of Safari | Range | Runs |", "|---|---:|---:|---:|"]
    for name, values in sorted(ratios.items()):
        lines.append(f"| {name} | {statistics.median(values) * 100:.0f}% | "
                     f"{min(values) * 100:.0f} to {max(values) * 100:.0f}% | {len(values)} |")
    return "\n".join(lines)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    print("### Speedometer 3.1: what Koru's page scripts cost\n")
    print(table(rows(sys.argv[1])))
    print(controls(sys.argv[1]))


if __name__ == "__main__":
    main()
