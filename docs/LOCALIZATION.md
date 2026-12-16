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

## Strings kept as data

Command titles are English data in `BrowserCore/BuiltInCommands.swift`, which can't use
`String(localized:)` with a key the compiler sees (it is a variable by the time a menu or the
command bar shows it). `scripts/runtime-strings.py` writes them into
`BrowserUI/RuntimeStrings.swift`, so they reach the catalog like any other string. Run it after
adding or renaming a command; a Linux CI step fails when it is out of date.

## The catalog check

The macOS CI build compiles with `SWIFT_EMIT_LOC_STRINGS=YES`, runs `xcstringstool sync` on the
catalog and `scripts/catalog-check.py` compares the result with what is committed. A new,
changed or unused string fails the build. The fix is to commit the synced catalog as
`App/Localizable.xcstrings`. It is the run's `string-catalog` artifact, and it is also printed
in the job's log for agents that can't download artifacts:

```sh
gh run download <run-id> -n string-catalog -D App
# or
gh api repos/Saissaken/koru/actions/jobs/<job-id>/logs \
  | python3 -I scripts/catalog-check.py --from-log > App/Localizable.xcstrings
```

Xcode does the same sync locally when you build.

## Writing strings that translate well

- Whole sentences, never glued pieces: `"Close \(count) tabs"`, not `"Close " + "\(count)" + " tabs"`.
- Interpolate values, so translators can move them: `String(localized: "Allow “\(site)” to use the camera?")`.
- Add a `comment:` when the meaning isn't obvious from the text (a verb or a noun, where it shows).
- Leave room: German and Finnish run about 30% longer than English, and a layout must not cut them.
- Use Apple's terms for the system's own things (Settings, Dock, Finder, Full Screen), as Safari does.

## Plan

See "Every language" in [BACKLOG.md](BACKLOG.md): catalog and checks first, then
pseudo-localization and right-to-left screenshots in CI, then languages in batches.
