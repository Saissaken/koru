# Localization

Koru speaks the language a person picked in macOS: System Settings › General › Language & Region,
for the whole Mac or for Koru alone under Applications. There is no language picker inside Koru.
When a language has no translation, Koru falls back to English.

## Where strings live

- Code and docs are in English. Every UI string is written in English in the code, through
  `String(localized:)`, `LocalizedStringKey` (SwiftUI's `Text("…")`, `Button("…")`) or
  `LocalizedStringResource` for our own helpers that take a title (see `MainMenu.swift`).
- Translations live only in **`App/Localizable.xcstrings`**, one String Catalog in the app target.
  Package code looks strings up in the main bundle by default, so a `Text("…")` in `BrowserUI`
  or in a feature finds its translation there without `bundle:` arguments.
- `App/InfoPlist.xcstrings` translates the Info.plist texts macOS shows for Koru (camera,
  microphone and location prompts).
- Text that comes from the web, file names, profile names and the names of other products
  (Safari, Arc, Claude) is not translated.

## How strings reach the catalog

Nobody edits the catalog by hand to add a string, and pull requests don't touch it: write the
English string in the code and it arrives on its own.

- Every nightly is built with `SWIFT_EMIT_LOC_STRINGS=YES`. After publishing, `release.yml` runs
  `xcstringstool sync` with the build's `.stringsdata` files on the newest main and commits the
  catalog (`String Catalog: new strings from Koru N [skip ci]`). It only adds strings, so a
  translation is never lost, and it never blocks a release. `scripts/catalog-check.py` writes
  how many strings each language has translated into the run's summary.
- Command titles are English data in `BrowserCore/BuiltInCommands.swift`, looked up at run time,
  so the compiler can't see them as keys. Before the build, `scripts/runtime-strings.py` writes
  them into `BrowserUI/RuntimeStrings.swift` (ignored by git) as `String(localized:)` calls.
- Command errors work the same way. `CommandError` stays English for agents and the `koru` CLI;
  the toast a person sees comes from `BrowserModel.message(for:)`, which translates each kind of
  error and looks up an `unavailable("…")` reason as a key. The script lists every reason without
  values from all packages. A reason with values (`"\(name) is off."`) stays English unless the
  code that throws it uses `String(localized:)`.
- Core data shown in the UI is formatted there: the downloads panel and ⌘T show a download's
  state with `Download.localizedStatus` (sizes and percent in the person's format), while
  `downloads.list` keeps `statusText` in English. The import summary is only a command result for
  agents and the CLI; people see the translated "Imported from …" toast.
- A new string shows in English until the next batch of translations adds it.

## Adding translations

Translations come in their own pull requests, a batch of strings or languages at a time:

```sh
python3 -I scripts/catalog-merge.py fr translations-fr.json
```

The input maps each English key to its translation, or to a plural object
(`{"one": "%lld tab", "other": "%lld tabs"}`) when the wording depends on a number. The script
fails when a key is missing or a placeholder (`%@`, `%lld`) is lost; reordered placeholders are
numbered (`%2$@ … %1$@`). Translators follow Apple's own terms for that language, as in Safari.
Strings the code no longer uses can be removed in the same pull request.

## Checking how it looks

Every day (and on CI runs started with `full`), the macOS job takes the UX screenshots three
more times, into the `ux-screenshots` artifact:

- `de/`: German, with `-NSShowNonLocalizedStrings YES`, so any text without a translation shows
  in [CAPITALS]. German is also among the longest languages.
- `rtl/`: English forced right to left, as Arabic and Hebrew are. Everything should mirror.
- `long/`: `-NSDoubleLocalizedStrings YES`, every string twice as long, to find cut or
  overlapping text.

## Writing strings that translate well

- Whole sentences, never glued pieces: `"Close \(count) tabs"`, not `"Close " + "\(count)" + " tabs"`.
- Interpolate values, so translators can move them: `String(localized: "Allow “\(site)” to use the camera?")`.
- Add a `comment:` when the meaning isn't obvious from the text (a verb or a noun, where it shows).
- Leave room: German and Finnish run about 30% longer than English, and a layout must not cut them.
- Use Apple's terms for the system's own things (Settings, Dock, Finder, Full Screen), as Safari does.

## Plan

The backlog item "Every language" ([BACKLOG.md](BACKLOG.md)), in order:

1. *Done (#87):* one String Catalog in the app that every nightly fills with new strings by
   itself, and the first 11 languages (Spanish for Spain and Latin America, Portuguese
   (Brazil), French, German, Italian, Japanese, Simplified Chinese, Korean, Russian, Dutch).
2. *In progress:* German, right-to-left and double-length runs of the UI screenshots in CI,
   to find untranslated text and layouts that cut or overlap; next, fix what they show. Done:
   every string translated, and core messages shown in the UI (download states, command errors)
   reach the catalog, translated too.
3. *Done:* every macOS UI language, in batches, with Apple's terms for system things:
   Traditional Chinese, Polish, Turkish, Ukrainian, Swedish, Danish, Norwegian, Finnish, Czech,
   Arabic and Hebrew (right-to-left review: back and forward arrows, and the folder and
   Archive arrows, follow the reading direction), Hindi, Thai, Vietnamese, Indonesian, Catalan,
   Portuguese (Portugal), Romanian, Croatian, Slovak, Hungarian, Greek and Malay. English
   variants (UK, Australia) use English: the catalog would repeat every string for a few spellings.
4. The website and docs in the same languages.
