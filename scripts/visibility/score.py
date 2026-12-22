"""Scoring for the AI visibility benchmark. Pure functions, no network, so they are tested.

An answer is one engine's reply to one prompt in one run: its text and the URLs it cited.
See growth/README.md for what each metric means.
"""
from __future__ import annotations

import math
import re
from dataclasses import dataclass, field


@dataclass
class Answer:
    engine: str
    prompt_id: str
    intent: str
    branded: bool
    run: int
    text: str
    citations: list[str] = field(default_factory=list)
    error: str | None = None
    model: str | None = None


def compile_brands(brands: dict[str, str]) -> dict[str, re.Pattern[str]]:
    return {name: re.compile(rf"(?<![\w-])(?:{pattern})(?![\w-])", re.IGNORECASE) for name, pattern in brands.items()}


def mentions(text: str, patterns: dict[str, re.Pattern[str]]) -> list[str]:
    """Brands named in the text, in the order they first appear."""
    found = [(m.start(), name) for name, rx in patterns.items() if (m := rx.search(text))]
    return [name for _, name in sorted(found)]


def cites_us(citations: list[str], our_urls: list[str]) -> bool:
    lowered = [c.lower() for c in citations]
    return any(u in c for c in lowered for u in our_urls)


def wilson(successes: int, total: int, z: float = 1.96) -> tuple[float, float]:
    """95% Wilson score interval for a proportion; (0, 0) when there is nothing to count."""
    if total == 0:
        return (0.0, 0.0)
    p = successes / total
    denom = 1 + z * z / total
    centre = (p + z * z / (2 * total)) / denom
    margin = z * math.sqrt(p * (1 - p) / total + z * z / (4 * total * total)) / denom
    return (max(0.0, centre - margin), min(1.0, centre + margin))


def rate(successes: int, total: int) -> dict:
    low, high = wilson(successes, total)
    return {
        "rate": round(successes / total, 4) if total else 0.0,
        "low": round(low, 4),
        "high": round(high, 4),
        "n": total,
    }


def summarize(answers: list[Answer], patterns: dict[str, re.Pattern[str]], ours: str, our_urls: list[str]) -> dict:
    """Metrics per engine and overall. Branded prompts are kept apart from the headline numbers."""
    ok = [a for a in answers if not a.error]

    def block(group: list[Answer]) -> dict:
        named = [mentions(a.text, patterns) for a in group]
        ours_named = sum(ours in n for n in named)
        all_mentions = sum(len(n) for n in named)
        positions = sorted(n.index(ours) + 1 for n in named if ours in n)
        competitors: dict[str, int] = {}
        for n in named:
            for name in n:
                competitors[name] = competitors.get(name, 0) + 1
        return {
            "mention": rate(ours_named, len(group)),
            "citation": rate(sum(cites_us(a.citations, our_urls) for a in group), len(group)),
            "share_of_voice": round(ours_named / all_mentions, 4) if all_mentions else 0.0,
            "median_position": positions[len(positions) // 2] if positions else None,
            "brands": dict(sorted(competitors.items(), key=lambda kv: (-kv[1], kv[0]))),
        }

    engines = sorted({a.engine for a in answers})
    intents = sorted({a.intent for a in ok if not a.branded})
    unbranded = [a for a in ok if not a.branded]
    branded = [a for a in ok if a.branded]
    return {
        "answers": len(answers),
        "errors": len(answers) - len(ok),
        "unbranded": block(unbranded),
        "branded": block(branded),
        "by_engine": {e: block([a for a in unbranded if a.engine == e]) for e in engines},
        "by_intent": {i: block([a for a in unbranded if a.intent == i]) for i in intents},
    }


def changed(this_week: dict, last_week: dict) -> bool:
    """True only when the intervals don't overlap: smaller moves are noise, not progress."""
    return this_week["low"] > last_week["high"] or this_week["high"] < last_week["low"]
