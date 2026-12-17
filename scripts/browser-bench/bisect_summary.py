#!/usr/bin/env python3
"""One table from the speed-bisect jobs (.github/workflows/speed-bisect.yml).

    bisect_summary.py DIR      reads DIR/bisect-<variant>.json, prints Markdown

Each report holds Safari and Koru on the same runner. The ratio Koru/Safari cancels out how fast
that runner was; "gain" is how much of Safari's score that variant wins back over Koru as shipped
(variant "none"). Standard library only.
"""
import json
import pathlib
import sys


def score(report, browser_id):
    for entry in report.get("browsers", []):
        if entry.get("id") == browser_id:
            value = entry.get("results", {}).get("speedometer", {}).get("score")
            return value if isinstance(value, (int, float)) else None
    return None


def rows(folder):
    found = {}
    for path in sorted(pathlib.Path(folder).glob("bisect-*.json")):
        variant = path.stem[len("bisect-"):]
        report = json.loads(path.read_text())
        safari, koru = score(report, "safari"), score(report, "koru")
        found[variant] = (safari, koru, koru / safari if safari and koru else None)
    return found


def table(found):
    base = found.get("none", (None, None, None))[2]
    lines = ["| Scripts left out | Safari | Koru | Koru / Safari | Gain over shipped |",
             "|---|---:|---:|---:|---:|"]
    order = sorted(found, key=lambda v: (v != "none", v != "all", -(found[v][2] or 0)))
    for variant in order:
        safari, koru, ratio = found[variant]
        gain = f"{(ratio - base) * 100:+.1f} pts" if ratio is not None and base is not None and variant != "none" else ""
        cell = lambda x, f: f.format(x) if x is not None else "failed"
        lines.append(f"| {variant} | {cell(safari, '{:.2f}')} | {cell(koru, '{:.2f}')} | "
                     f"{cell(ratio and ratio * 100, '{:.0f}%')} | {gain} |")
    return "\n".join(lines)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    print("### Speedometer 3.1: what Koru's page scripts cost\n")
    print(table(rows(sys.argv[1])))


if __name__ == "__main__":
    main()
