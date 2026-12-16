"""Answer engines the visibility benchmark asks, each with web search on, as a person would use them.

Each engine runs only when its API key is set, and returns (text, cited URLs, model that
answered). The question goes in alone, with no system prompt, so the answer is what anyone asking it would get.
Models are pinned here; changing one is a new benchmark series (say so in the PR).
"""
from __future__ import annotations

import json
import os
import urllib.request

TIMEOUT = 120

# Pinned models. Override with VISIBILITY_<ENGINE>_MODEL only to test; weekly runs use these.
MODELS = {
    "claude": os.environ.get("VISIBILITY_CLAUDE_MODEL", "claude-opus-5-5"),
    "openai": os.environ.get("VISIBILITY_OPENAI_MODEL", "gpt-5"),
    "perplexity": os.environ.get("VISIBILITY_PERPLEXITY_MODEL", "sonar"),
    # The alias follows Google's current Flash model (free tier); the exact version answered is
    # recorded with each answer, so a model change shows in the results.
    "gemini": os.environ.get("VISIBILITY_GEMINI_MODEL", "gemini-flash-latest"),
}
KEYS = {
    "claude": "ANTHROPIC_API_KEY",
    "openai": "OPENAI_API_KEY",
    "perplexity": "PERPLEXITY_API_KEY",
    "gemini": "GEMINI_API_KEY",
}


def available() -> list[str]:
    return [name for name, key in KEYS.items() if os.environ.get(key)]


def _post(url: str, body: dict, headers: dict) -> dict:
    request = urllib.request.Request(
        url, data=json.dumps(body).encode(), method="POST",
        headers={"Content-Type": "application/json", **headers},
    )
    with urllib.request.urlopen(request, timeout=TIMEOUT) as response:
        return json.load(response)


def ask_claude(question: str) -> tuple[str, list[str], str]:
    import anthropic  # Installed by the workflow; only needed when the key is set.

    client = anthropic.Anthropic()
    messages = [{"role": "user", "content": question}]
    text, urls = [], []
    # A long search can pause the turn; send the reply back to let it finish.
    for _ in range(4):
        response = client.beta.messages.create(
            model=MODELS["claude"],
            max_tokens=16000,
            output_config={"effort": "low"},
            tools=[{"type": "web_search_20260318", "name": "web_search", "max_uses": 5}],
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            messages=messages,
        )
        if response.stop_reason == "refusal":
            raise RuntimeError("refusal")
        for block in response.content:
            if block.type == "text":
                text.append(block.text)
                for citation in block.citations or []:
                    url = getattr(citation, "url", None)
                    if url:
                        urls.append(url)
        if response.stop_reason != "pause_turn":
            break
        messages = [*messages, {"role": "assistant", "content": response.content}]
    return "".join(text), urls, response.model


def ask_openai(question: str) -> tuple[str, list[str], str]:
    data = _post(
        "https://api.openai.com/v1/responses",
        {"model": MODELS["openai"], "input": question, "tools": [{"type": "web_search"}]},
        {"Authorization": f"Bearer {os.environ['OPENAI_API_KEY']}"},
    )
    text, urls = [], []
    for item in data.get("output", []):
        for part in item.get("content", []) if item.get("type") == "message" else []:
            text.append(part.get("text", ""))
            urls += [a["url"] for a in part.get("annotations", []) if a.get("url")]
    return "".join(text), urls, data.get("model", MODELS["openai"])


def ask_perplexity(question: str) -> tuple[str, list[str], str]:
    data = _post(
        "https://api.perplexity.ai/chat/completions",
        {"model": MODELS["perplexity"], "messages": [{"role": "user", "content": question}]},
        {"Authorization": f"Bearer {os.environ['PERPLEXITY_API_KEY']}"},
    )
    text = data["choices"][0]["message"]["content"]
    urls = data.get("citations") or [r.get("url") for r in data.get("search_results", []) if r.get("url")]
    return text, urls, data.get("model", MODELS["perplexity"])


def ask_gemini(question: str) -> tuple[str, list[str], str]:
    model = MODELS["gemini"]
    data = _post(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
        {"contents": [{"parts": [{"text": question}]}], "tools": [{"google_search": {}}]},
        {"x-goog-api-key": os.environ["GEMINI_API_KEY"]},
    )
    candidate = data["candidates"][0]
    text = "".join(p.get("text", "") for p in candidate.get("content", {}).get("parts", []))
    # Grounding links are redirects; the title carries the cited site's domain.
    chunks = candidate.get("groundingMetadata", {}).get("groundingChunks", [])
    urls = [f"{c['web'].get('title', '')} {c['web'].get('uri', '')}" for c in chunks if c.get("web")]
    return text, urls, data.get("modelVersion", model)


ASK = {"claude": ask_claude, "openai": ask_openai, "perplexity": ask_perplexity, "gemini": ask_gemini}
