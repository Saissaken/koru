#!/usr/bin/env python3
"""Writes the HSTS preload list Koru carries, from Chromium's copy (the list hstspreload.org feeds).

Usage: hsts_preload.py <output>   (run by .github/workflows/hsts-preload.yml every week)

Keeps the entries in force-https mode: one host per line, `=host` for a host listed without
its subdomains. Koru never offers Visit Anyway on a certificate error for these
(BrowserCore/CertificateExceptions.swift).
"""
import base64
import json
import sys
import urllib.request

SOURCE = ("https://chromium.googlesource.com/chromium/src/+/main/"
          "net/http/transport_security_state_static.json?format=TEXT")
# The real list has well over 100,000 entries; far fewer means a broken download or format.
MINIMUM = 50_000


def entries(text):
    # The file is JSON with // comment lines.
    data = json.loads("\n".join(line for line in text.splitlines() if not line.lstrip().startswith("//")))
    for entry in data["entries"]:
        name = entry.get("name", "").strip().lower().rstrip(".")
        if entry.get("mode") != "force-https" or not name:
            continue
        yield name if entry.get("include_subdomains") else "=" + name


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with urllib.request.urlopen(SOURCE, timeout=120) as response:
        text = base64.b64decode(response.read()).decode("utf-8")
    hosts = sorted(set(entries(text)), key=lambda line: line.lstrip("="))
    if len(hosts) < MINIMUM:
        sys.exit(f"Only {len(hosts)} entries in force-https mode; expected at least {MINIMUM}. Not writing the list.")
    with open(sys.argv[1], "w", encoding="utf-8") as output:
        output.write("# HSTS preload list, from Chromium's transport_security_state_static.json.\n")
        output.write("# Written by scripts/hsts_preload.py every week; don't edit by hand.\n")
        output.write("\n".join(hosts) + "\n")
    print(f"Wrote {len(hosts)} hosts to {sys.argv[1]}.")


if __name__ == "__main__":
    main()
