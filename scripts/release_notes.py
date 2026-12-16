#!/usr/bin/env python3
"""Release notes from RELEASE_NOTES.md.

Every build has one number, and that number is its version. Lines wait under `## Unreleased`,
or in a file of their own in `changes/` (one per pull request, so parallel work never collides),
until a build ships them; the release then moves them under `## <build>` and deletes the files.

  release_notes.py body FILE SECTION      One section as Markdown, for a GitHub release.
  release_notes.py lines FILE             The Unreleased lines, raw, one item per block.
  release_notes.py stamp FILE BUILD LINES Moves those Unreleased lines under `## BUILD`.
  release_notes.py since FILE FROM TO     Markdown for builds after FROM up to TO, newest first.

Same rules as BrowserCore's ReleaseNotes: `## Title` headings, `- Kind: text` lines, wrapped
lines indented by two spaces.
"""
import datetime
import glob
import os
import re
import sys

KINDS = ("New", "Improved", "Fixed")
# The day a build shipped, on the line under its heading: `_2026-12-16_`. The app shows it.
DATE = re.compile(r"^_\d{4}-\d{2}-\d{2}_$")


def parse(text):
    """(preamble lines, [(title, [item blocks])]). An item block is its raw lines."""
    preamble, sections, _ = parse_dated(text)
    return preamble, sections


def parse_dated(text):
    """Like parse, plus {title: date line} for the builds that have one."""
    preamble, sections, dates = [], [], {}
    for raw in text.splitlines():
        if raw.startswith("## "):
            sections.append((raw[3:].strip(), []))
        elif sections and not sections[-1][1] and DATE.match(raw.strip()):
            dates[sections[-1][0]] = raw.strip()
        elif not sections:
            preamble.append(raw)
        elif raw.startswith("- "):
            sections[-1][1].append([raw])
        elif raw.startswith("  ") and raw.strip() and sections[-1][1]:
            sections[-1][1][-1].append(raw)
    return preamble, sections, dates


def render(preamble, sections, dates=None):
    out = "\n".join(preamble).rstrip("\n") + "\n"
    for title, items in sections:
        out += f"\n## {title}\n"
        if dates and title in dates:
            out += dates[title] + "\n"
        if items:
            out += "\n" + "".join("\n".join(block) + "\n" for block in items)
    return out


def markdown(items):
    lines = []
    for block in items:
        item = " ".join(line.strip() for line in block)[2:]
        for kind in KINDS:
            if item.startswith(kind + ":"):
                item = f"**{kind}**:{item[len(kind) + 1:]}"
                break
        lines.append(f"- {item}")
    return "\n".join(lines)


def read(path):
    with open(path, encoding="utf-8") as f:
        return parse(f.read())


def body(path, title):
    _, sections = read(path)
    found = dict(sections)
    return markdown(found.get(title) or found.get("Unreleased") or [])


def fragments(path):
    """The files in `changes/` next to the notes, with their item blocks."""
    folder = os.path.join(os.path.dirname(os.path.abspath(path)), "changes")
    found = []
    for file in sorted(glob.glob(os.path.join(folder, "*.md"))):
        if os.path.basename(file) == "README.md":
            continue
        with open(file, encoding="utf-8") as f:
            _, sections = parse("## x\n" + f.read())
        found.append((file, sections[0][1]))
    return found


def unreleased_lines(path):
    _, sections = read(path)
    items = list(dict(sections).get("Unreleased", []))
    for _, blocks in fragments(path):
        items += blocks
    return "".join("\n".join(block) + "\n" for block in items)


def stamp(path, build, shipped_path):
    """Moves the shipped lines out of Unreleased into a section for the build, right below it.
    Lines added after the build started stay in Unreleased for the next one."""
    with open(shipped_path, encoding="utf-8") as f:
        _, parsed = parse("## x\n" + f.read())
    shipped_blocks = parsed[0][1]
    shipped = {block[0] for block in shipped_blocks}
    with open(path, encoding="utf-8") as f:
        preamble, sections, dates = parse_dated(f.read())
    # Shipped files go away; their lines live under the build number from now on.
    for file, blocks in fragments(path):
        if blocks and all(block[0] in shipped for block in blocks):
            os.remove(file)
    if any(title == build for title, _ in sections):
        return
    index = next((i for i, (title, _) in enumerate(sections) if title == "Unreleased"), None)
    if index is None:
        sections.insert(0, ("Unreleased", []))
        index = 0
    waiting = sections[index][1]
    sections[index] = ("Unreleased", [block for block in waiting if block[0] not in shipped])
    moved = shipped_blocks
    sections.insert(index + 1, (build, moved))
    dates[build] = datetime.datetime.now(datetime.timezone.utc).strftime("_%Y-%m-%d_")
    with open(path, "w", encoding="utf-8") as f:
        f.write(render(preamble, sections, dates))


def since(path, start, end):
    _, sections = read(path)
    parts = []
    for title, items in sections:
        if title.isdigit() and int(start) < int(title) <= int(end) and items:
            parts.append(markdown(items))
    return "\n".join(parts)


def main(argv):
    if len(argv) == 2 and argv[0] not in ("body", "lines", "stamp", "since"):
        argv = ["body"] + argv  # The old form: FILE SECTION.
    command, args = argv[0], argv[1:]
    if command == "body" and len(args) == 2:
        print(body(*args))
    elif command == "lines" and len(args) == 1:
        sys.stdout.write(unreleased_lines(*args))
    elif command == "stamp" and len(args) == 3:
        stamp(*args)
    elif command == "since" and len(args) == 3:
        print(since(*args))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
