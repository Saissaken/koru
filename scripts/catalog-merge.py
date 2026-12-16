#!/usr/bin/env python3
"""Adds one language's translations to the String Catalogs.

The input is a JSON object, English key -> translation. A translation is a string or, for a key
with one integer whose wording depends on it, a plural object such as
{"one": "%lld tab", "other": "%lld tabs"}. Keys of App/InfoPlist.xcstrings go there; the rest go
to App/Localizable.xcstrings. Every key the catalogs have must be translated, and every
placeholder kept. See docs/LOCALIZATION.md.

    python3 -I scripts/catalog-merge.py <language> <translations.json>
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
CATALOGS = [ROOT / "App/Localizable.xcstrings", ROOT / "App/InfoPlist.xcstrings"]
SPEC = re.compile(r"%(?:\d+\$)?(lld|ld|d|@|lf|f)")
INTEGER = {"lld", "ld", "d"}


def unit(value: str) -> dict:
    return {"stringUnit": {"state": "translated", "value": value}}


def english(key: str, entry: dict) -> str:
    return entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", key)


def check(key: str, source: str, value) -> list[str]:
    want = sorted(SPEC.findall(source))
    forms = value.values() if isinstance(value, dict) else [value]
    problems = []
    for text in forms:
        got = sorted(SPEC.findall(text))
        if isinstance(value, dict):  # a plural form may leave out the number ("one tab")
            got, want_here = [s for s in got if s not in INTEGER], [s for s in want if s not in INTEGER]
        else:
            want_here = want
        if got != want_here:
            problems.append(f"{key!r}: placeholders {got} in {text!r}, expected {want_here}")
    if isinstance(value, dict) and "other" not in value:
        problems.append(f"{key!r}: a plural needs an 'other' form")
    return problems


def main() -> int:
    language, translations = sys.argv[1], json.loads(pathlib.Path(sys.argv[2]).read_text(encoding="utf-8"))
    problems, used = [], set()
    for path in CATALOGS:
        catalog = json.loads(path.read_text(encoding="utf-8"))
        for key, entry in catalog["strings"].items():
            if entry.get("shouldTranslate") is False:
                continue
            if key not in translations:
                problems.append(f"{key!r}: no translation")
                continue
            used.add(key)
            value = translations[key]
            problems += check(key, english(key, entry), value)
            if isinstance(value, dict):
                localized = {"variations": {"plural": {form: unit(text) for form, text in value.items()}}}
            else:
                localized = unit(value)
            entry.setdefault("localizations", {})[language] = localized
        path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : ")) + "\n",
                        encoding="utf-8")
    problems += [f"{key!r}: not in any catalog" for key in sorted(set(translations) - used)]
    for problem in problems:
        print(problem)
    print(f"{language}: {len(used)} strings, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
