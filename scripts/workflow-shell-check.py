#!/usr/bin/env python3
"""Fails when a workflow step can stop on a test that is only meant to skip something.

GitHub runs `run:` blocks with `bash -e`. A line like `[[ -e "$f" ]] && touch "$f"` is safe in
the middle of a block, but it returns 1 when the test is false, and two places turn that 1 into
a failed step:

- the last command of the block (the step exits with it), and
- the last command of a loop that is part of a pipeline (`... | while read f; do ...; done`):
  the pipeline takes the loop's status and `-e` stops the step.

Release 162 failed this way: the last changed file was a deleted one. Use `if ...; then ...; fi`.
A line that really means it ends with `workflow-shell-check: ignore`.
"""
import re
import subprocess
import sys

import yaml

IGNORE = "workflow-shell-check: ignore"
# A bare test followed by && and no || fallback: `[[ ... ]] && cmd`, `[ ... ] && cmd`, `test ... && cmd`.
BARE_TEST = re.compile(r"^(?:\[\[?\s|test\s)[^|]*&&(?!.*\|\|)")
PIPED_LOOP = re.compile(r"\|\s*while\b.*?\bdo\b(.*?)\bdone\b", re.DOTALL)


def statements(text):
    """Commands of a shell fragment, split on new lines and `;`, without comments or blanks."""
    out = []
    for line in text.splitlines():
        if IGNORE in line:
            out.append("")
            continue
        line = re.sub(r"(^|\s)#.*$", "", line)
        out.extend(part.strip() for part in line.split(";"))
    return [s for s in out if s]


def problems(run):
    found = []
    last = statements(run)
    if last and BARE_TEST.match(last[-1]):
        found.append(f"last command can fail the step: {last[-1]}")
    for loop in PIPED_LOOP.finditer(run):
        body = statements(loop.group(1))
        if body and BARE_TEST.match(body[-1]):
            found.append(f"last command of a piped loop can fail the step: {body[-1]}")
    return found


def steps(workflow):
    for job in (workflow.get("jobs") or {}).values():
        for step in job.get("steps") or []:
            if isinstance(step, dict) and isinstance(step.get("run"), str):
                shell = step.get("shell") or (job.get("defaults") or {}).get("run", {}).get("shell", "bash")
                if "bash" in shell or shell == "sh":
                    yield step.get("name", "(unnamed step)"), step["run"]


def main(paths):
    if not paths:
        paths = subprocess.run(["git", "ls-files", ".github/workflows/*.yml", ".github/workflows/*.yaml"],
                               capture_output=True, text=True, check=True).stdout.split()
    failed = False
    for path in paths:
        with open(path, encoding="utf-8") as f:
            workflow = yaml.safe_load(f) or {}
        for name, run in steps(workflow):
            for problem in problems(run):
                failed = True
                print(f"{path}: step \"{name}\": {problem}")
    if failed:
        print("Use `if ...; then ...; fi` instead of `test && command` there (see the top of this script).")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
