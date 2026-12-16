"""Weekly AI visibility benchmark: do answer engines recommend Koru when people ask about browsers?

Asks every frozen prompt in growth/prompts.json, several times, on every engine
whose API key is set, and scores the answers with score.py. Writes the raw answers and a
summary, appends one line to history.jsonl and prints a Markdown report.

  python3 scripts/visibility/run.py --out results/2026-12-21 [--runs 3] [--engines claude,gemini]
  python3 scripts/visibility/run.py --out /tmp/v --dry-run   # canned answers, no network

Method and metrics: growth/README.md.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import datetime
import json
import pathlib
import sys
import urllib.request

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import engines  # noqa: E402
from score import Answer, changed, compile_brands, summarize  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
BENCH = ROOT / "growth"


def ask(engine: str, prompt: dict, run: int, dry: bool) -> Answer:
    base = dict(engine=engine, prompt_id=prompt["id"], intent=prompt["intent"], branded=prompt["branded"], run=run)
    if dry:
        canned = "Safari, Arc and Zen. Koru is a newer open-source option." if run % 2 else "Safari or Brave."
        return Answer(**base, text=canned, citations=["https://saissaken.github.io/koru/"] if run % 2 else [])
    try:
        text, urls, model = engines.ASK[engine](prompt["text"])
        return Answer(**base, text=text, citations=urls, model=model)
    except Exception as error:  # One failed answer is counted as an error, never fatal.
        return Answer(**base, text="", error=f"{type(error).__name__}: {error}"[:300])


def github_stats() -> dict:
    """Stars, forks and watchers: public, keyless, a slow-moving signal of people finding Koru."""
    try:
        with urllib.request.urlopen("https://api.github.com/repos/Saissaken/koru", timeout=30) as response:
            repo = json.load(response)
        return {k: repo.get(k) for k in ("stargazers_count", "forks_count", "subscribers_count")}
    except Exception as error:
        return {"error": str(error)}


def pct(block: dict) -> str:
    return f"{block['rate'] * 100:.0f}% ({block['low'] * 100:.0f}–{block['high'] * 100:.0f}, n={block['n']})"


def report(summary: dict, previous: dict | None, meta: dict) -> str:
    u = summary["unbranded"]
    lines = [
        f"## AI visibility, {meta['date']}",
        "",
        f"Engines: {', '.join(meta['engines']) or 'none (no API keys set)'} · prompts v{meta['prompts_version']} · "
        f"{meta['runs']} runs each · {summary['answers']} answers, {summary['errors']} errors",
        "",
        "| Metric (unbranded prompts) | This week | Moved? |",
        "|---|---|---|",
    ]
    for key, label in (("mention", "Koru named"), ("citation", "Our site or repo cited")):
        moved = ""
        if previous:
            before = previous["unbranded"][key]
            moved = "yes" if changed(u[key], before) else "no (within noise)"
        lines.append(f"| {label} | {pct(u[key])} | {moved} |")
    lines.append(f"| Share of voice | {u['share_of_voice'] * 100:.1f}% of browser mentions | |")
    lines.append(f"| Median position when named | {u['median_position'] or '–'} | |")
    lines.append(f"| Branded prompts: Koru named | {pct(summary['branded']['mention'])} | |")
    lines += ["", "| Intent | Koru named | Top brands |", "|---|---|---|"]
    for intent, block in summary["by_intent"].items():
        top = ", ".join(f"{b} {n}" for b, n in list(block["brands"].items())[:4])
        lines.append(f"| {intent} | {pct(block['mention'])} | {top} |")
    if meta.get("github"):
        g = meta["github"]
        lines += ["", f"GitHub: {g.get('stargazers_count')} stars, {g.get('forks_count')} forks, {g.get('subscribers_count')} watchers."]
    if meta.get("seo"):
        s = meta["seo"]
        lines.append(f"Site SEO check: {s['score']} ({s['passed']}/{s['checks']} checks on {s['pages']} pages).")
    return "\n".join(lines) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=pathlib.Path)
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--engines", default="")
    parser.add_argument("--history", type=pathlib.Path, default=None, help="history.jsonl to read last week from and append to")
    parser.add_argument("--seo", type=pathlib.Path, default=None, help="JSON from website/scripts/seo-check.mjs --json")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    prompts = json.loads((BENCH / "prompts.json").read_text())
    brands = json.loads((BENCH / "brands.json").read_text())
    chosen = [e for e in args.engines.split(",") if e] or (["dry"] if args.dry_run else engines.available())

    jobs = [(e, p, r) for e in chosen for p in prompts["prompts"] for r in range(args.runs)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        answers = list(pool.map(lambda job: ask(*job, args.dry_run), jobs))

    summary = summarize(answers, compile_brands(brands["brands"]), brands["ours"], brands["our_urls"])
    meta = {
        "date": datetime.date.today().isoformat(),
        "engines": chosen,
        "models": {e: engines.MODELS.get(e, "dry") for e in chosen},
        "prompts_version": prompts["version"],
        "runs": args.runs,
        "github": None if args.dry_run else github_stats(),
        "answered_by": sorted({f"{a.engine}:{a.model}" for a in answers if a.model}),
        "seo": json.loads(args.seo.read_text()) if args.seo and args.seo.exists() else None,
    }

    previous = None
    if args.history and args.history.exists():
        rows = [json.loads(line) for line in args.history.read_text().splitlines() if line.strip()]
        same = [r for r in rows if r["meta"]["prompts_version"] == meta["prompts_version"] and r["meta"]["engines"] == chosen]
        previous = same[-1]["summary"] if same else None

    args.out.mkdir(parents=True, exist_ok=True)
    with (args.out / "answers.jsonl").open("w") as f:
        for a in answers:
            f.write(json.dumps(dataclasses.asdict(a), ensure_ascii=False) + "\n")
    (args.out / "summary.json").write_text(json.dumps({"meta": meta, "summary": summary}, indent=2) + "\n")
    text = report(summary, previous, meta)
    (args.out / "report.md").write_text(text)
    if args.history and not args.dry_run:
        with args.history.open("a") as f:
            f.write(json.dumps({"meta": meta, "summary": summary}) + "\n")
    print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
