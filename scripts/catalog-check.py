#!/usr/bin/env python3
"""Says how complete each language of the String Catalog is.

The release workflow runs it after `xcstringstool sync` has added the strings of the new build
to App/Localizable.xcstrings (see docs/LOCALIZATION.md). It never fails: a string without a
translation shows in English until the next batch of translations.

    python3 -I scripts/catalog-check.py App/Localizable.xcstrings
"""
import json
import sys


def translated(entry: dict, language: str) -> bool:
    localized = entry.get("localizations", {}).get(language)
    if not localized:
        return False
    if "stringUnit" in localized:
        return localized["stringUnit"].get("state") == "translated"
    plural = localized.get("variations", {}).get("plural", {})
    return bool(plural) and all(form.get("stringUnit", {}).get("state") == "translated" for form in plural.values())


def main() -> int:
    with open(sys.argv[1], encoding="utf-8") as file:
        catalog = json.load(file)
    strings = {key: entry for key, entry in catalog["strings"].items()
               if key.strip() and entry.get("shouldTranslate") is not False}
    languages = sorted({language for entry in strings.values() for language in entry.get("localizations", {})}
                       - {catalog.get("sourceLanguage", "en")})
    print(f"| Language | Translated of {len(strings)} |")
    print("|---|---|")
    for language in languages:
        done = sum(translated(entry, language) for entry in strings.values())
        print(f"| {language} | {done} |")
    untranslated = sorted(key for key, entry in strings.items() if languages and not translated(entry, languages[0]))
    if untranslated:
        print(f"\nNot translated yet ({len(untranslated)}), for example: " + ", ".join(repr(key) for key in untranslated[:10]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
