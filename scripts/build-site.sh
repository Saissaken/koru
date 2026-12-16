#!/usr/bin/env bash
# Builds the website into _site/: site/ as it is, with the release notes from RELEASE_NOTES.md
# in place of <!-- RELEASE_NOTES --> in index.html. Needs only bash and python3.
#
#   scripts/build-site.sh [OUT]     OUT defaults to _site
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/_site}"

rm -rf "$OUT"
mkdir -p "$OUT"
cp -R "$ROOT/site/." "$OUT/"

python3 -I - "$ROOT/RELEASE_NOTES.md" "$OUT/index.html" <<'PY'
import html
import re
import sys

notes_path, page_path = sys.argv[1], sys.argv[2]
KINDS = ("New", "Improved", "Fixed")
SHOWN = 3  # Builds shown before "Older builds".

# Same rules as scripts/release_notes.py: `## Title` headings, `- Kind: text` lines,
# wrapped lines indented by two spaces. The intro before the first heading is skipped.
sections = []
with open(notes_path, encoding="utf-8") as f:
    for raw in f.read().splitlines():
        if raw.startswith("## "):
            sections.append((raw[3:].strip(), []))
        elif not sections:
            continue
        elif raw.startswith("- "):
            sections[-1][1].append(raw[2:].strip())
        elif raw.startswith("  ") and raw.strip() and sections[-1][1]:
            sections[-1][1][-1] += " " + raw.strip()


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)
    return text


def item(line):
    for kind in KINDS:
        if line.startswith(kind + ":"):
            body = line[len(kind) + 1:].strip()
            return f'<li><span class="kind {kind.lower()}">{kind}</span><span>{inline(body)}</span></li>'
    return f'<li><span class="kind"></span><span>{inline(line)}</span></li>'


def build(title, items):
    name = title if title == "Unreleased" else f"Koru {title}"
    rows = "\n".join("        " + item(line) for line in items)
    return (f'      <article class="build">\n        <h3>{html.escape(name)}</h3>\n'
            f"        <ul>\n{rows}\n        </ul>\n      </article>")


blocks = [build(title, items) for title, items in sections if items]
if not blocks:
    out = "      <p>No releases yet.</p>"
else:
    out = "\n".join(blocks[:SHOWN])
    if blocks[SHOWN:]:
        out += ('\n      <details class="older">\n        <summary>Older builds</summary>\n'
                + "\n".join(blocks[SHOWN:]) + "\n      </details>")

with open(page_path, encoding="utf-8") as f:
    page = f.read()
marker = "<!-- RELEASE_NOTES -->"
if marker not in page:
    sys.exit(f"{page_path} has no {marker}")
page = page.replace("      " + marker, out, 1).replace(marker, out, 1)
with open(page_path, "w", encoding="utf-8") as f:
    f.write(page)
print(f"Built {page_path} with {len(blocks)} builds of release notes.")
PY
