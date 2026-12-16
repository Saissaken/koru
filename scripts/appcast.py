#!/usr/bin/env python3
"""Adds or replaces one release in the Sparkle appcast.

Nightly: the appcast keeps a single nightly item (tagged with the nightly channel).
Stable: items accumulate, newest first. Only the latest few are kept.

Usage: appcast.py APPCAST CHANNEL VERSION BUILD URL LENGTH SIGNATURE
"""
import email.utils
import sys
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)
S = "{%s}" % SPARKLE
KEEP_STABLE = 10
MIN_SYSTEM = "15.4"


def load(path):
    try:
        tree = ET.parse(path)
        channel = tree.getroot().find("channel")
        if channel is not None:
            return tree, channel
    except (FileNotFoundError, ET.ParseError):
        pass
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")
    ET.SubElement(channel, "title").text = "Updates"
    return ET.ElementTree(rss), channel


def is_nightly(item):
    tag = item.find(S + "channel")
    return tag is not None and tag.text == "nightly"


def main(path, channel_name, version, build, url, length, signature):
    tree, channel = load(path)
    items = channel.findall("item")
    for item in items:
        if channel_name == "nightly" and is_nightly(item):
            channel.remove(item)
        elif item.findtext(S + "version") == build:
            channel.remove(item)

    item = ET.Element("item")
    ET.SubElement(item, "title").text = f"{version} ({build})" if channel_name == "stable" else f"Nightly {build}"
    ET.SubElement(item, "pubDate").text = email.utils.formatdate(usegmt=True)
    ET.SubElement(item, S + "version").text = build
    ET.SubElement(item, S + "shortVersionString").text = version
    ET.SubElement(item, S + "minimumSystemVersion").text = MIN_SYSTEM
    if channel_name == "nightly":
        ET.SubElement(item, S + "channel").text = "nightly"
    ET.SubElement(item, "enclosure", {
        "url": url,
        "length": str(length),
        "type": "application/octet-stream",
        S + "edSignature": signature,
    })

    first = next((i for i, el in enumerate(list(channel)) if el.tag == "item"), len(channel))
    channel.insert(first, item)

    stable = [el for el in channel.findall("item") if not is_nightly(el)]
    for old in stable[KEEP_STABLE:]:
        channel.remove(old)

    ET.indent(tree)
    tree.write(path, xml_declaration=True, encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 8:
        sys.exit(__doc__)
    main(*sys.argv[1:])
