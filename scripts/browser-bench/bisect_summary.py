#!/usr/bin/env python3
"""One table from the speed-bisect jobs (.github/workflows/speed-bisect.yml).

    bisect_summary.py DIR                 reads DIR/bisect-<variant>@<round>.json, prints Markdown
    bisect_summary.py DIR --gate 0.9      also fails when Koru as shipped (variant "none") scores
                                          less than 0.9 of the plain WKWebView app, round by round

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


def koru_to_plain(folder):
    """Koru as shipped over the plain WKWebView app, per round: both on the system WebKit, so
    this is what Koru adds, without Safari's own newer WebKit in the way."""
    ratios = []
    for path in sorted(pathlib.Path(folder).glob("bisect-none@*.json")):
        report = json.loads(path.read_text())
        koru, plain = score(report, "koru"), score(report, "plain")
        if koru and plain:
            ratios.append(koru / plain)
    return ratios


def main():
    args = sys.argv[1:]
    if len(args) not in (1, 3) or (len(args) == 3 and args[1] != "--gate"):
        sys.exit(__doc__)
    print("### Speedometer 3.1: what Koru's page scripts cost\n")
    print(table(rows(args[0])))
    print(controls(args[0]))
    if len(args) == 3:
        floor = float(args[2])
        ratios = koru_to_plain(args[0])
        if not ratios:
            sys.exit("::error::No round with both Koru and the plain WKWebView app: nothing to check.")
        median = statistics.median(ratios)
        print(f"\nKoru / plain WKWebView: {median * 100:.0f}% (rounds: {', '.join(f'{r * 100:.0f}%' for r in ratios)}), "
              f"floor {floor * 100:.0f}%.")
        if median < floor:
            sys.exit(f"::error::Koru scores {median * 100:.0f}% of a plain WKWebView on Speedometer, under the "
                     f"{floor * 100:.0f}% floor: something Koru adds to pages got slower. Run the Speed bisect to find it.")


if __name__ == "__main__":
    main()
