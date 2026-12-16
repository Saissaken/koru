#!/usr/bin/env python3
"""Prints one section of RELEASE_NOTES.md as Markdown, for a GitHub release.

Same rules as BrowserCore's ReleaseNotes: `## Title` headings, `- Kind: text` lines.
Falls back to Unreleased when the section doesn't exist.
"""
import sys

KINDS = ("New", "Improved", "Fixed")


def sections(text):
    result, current = {}, None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("## "):
            current = line[3:].strip()
            result[current] = []
        elif line.startswith("- ") and current is not None:
            result[current].append(line[2:])
        elif line and not line.startswith("#") and raw.startswith("  ") and current and result[current]:
            result[current][-1] += " " + line
    return result


def main():
    path, title = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as f:
        found = sections(f.read())
    items = found.get(title) or found.get("Unreleased") or []
    for item in items:
        for kind in KINDS:
            if item.startswith(kind + ":"):
                item = f"**{kind}**:{item[len(kind) + 1:]}"
                break
        print(f"- {item}")


if __name__ == "__main__":
    main()
