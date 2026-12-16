#!/usr/bin/env python3
"""The Sparkle appcast. Every build is one item, versioned by its build number.

New builds go to the nightly channel and are Apple silicon only, so Intel Macs skip them
(sparkle:hardwareRequirements). Promoting one to stable rebuilds it for both architectures
(release.yml adds it again with the new zip), then takes the channel and the requirement off.

Usage:
  appcast.py add APPCAST BUILD URL LENGTH SIGNATURE
  appcast.py promote APPCAST BUILD
"""
import email.utils
import sys
import xml.etree.ElementTree as ET

SPARKLE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
ET.register_namespace("sparkle", SPARKLE)
S = "{%s}" % SPARKLE
KEEP_STABLE = 10
KEEP_NIGHTLY = 10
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


def save(tree, channel, path):
    items = channel.findall("item")
    items.sort(key=lambda el: int(el.findtext(S + "version") or 0), reverse=True)
    for el in items:
        channel.remove(el)
    nightly = [el for el in items if is_nightly(el)][:KEEP_NIGHTLY]
    stable = [el for el in items if not is_nightly(el)][:KEEP_STABLE]
    for el in items:
        if el in nightly or el in stable:
            channel.append(el)
    ET.indent(tree)
    tree.write(path, xml_declaration=True, encoding="utf-8")


def add(path, build, url, length, signature):
    tree, channel = load(path)
    for item in channel.findall("item"):
        if item.findtext(S + "version") == build:
            channel.remove(item)
    item = ET.SubElement(channel, "item")
    ET.SubElement(item, "title").text = f"Koru {build}"
    ET.SubElement(item, "pubDate").text = email.utils.formatdate(usegmt=True)
    ET.SubElement(item, S + "version").text = build
    ET.SubElement(item, S + "shortVersionString").text = build
    ET.SubElement(item, S + "minimumSystemVersion").text = MIN_SYSTEM
    ET.SubElement(item, S + "hardwareRequirements").text = "arm64"
    ET.SubElement(item, S + "channel").text = "nightly"
    ET.SubElement(item, "enclosure", {
        "url": url,
        "length": str(length),
        "type": "application/octet-stream",
        S + "edSignature": signature,
    })
    save(tree, channel, path)


def promote(path, build):
    tree, channel = load(path)
    for item in channel.findall("item"):
        if item.findtext(S + "version") == build:
            for name in ("channel", "hardwareRequirements"):
                tag = item.find(S + name)
                if tag is not None:
                    item.remove(tag)
            save(tree, channel, path)
            return
    sys.exit(f"Build {build} isn't in the appcast; only the latest {KEEP_NIGHTLY} builds can be promoted.")


if __name__ == "__main__":
    if len(sys.argv) == 7 and sys.argv[1] == "add":
        add(*sys.argv[2:])
    elif len(sys.argv) == 4 and sys.argv[1] == "promote":
        promote(*sys.argv[2:])
    else:
        sys.exit(__doc__)
