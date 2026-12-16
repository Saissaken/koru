# Working on this repo

Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) first.

## Rules

- `BrowserCore` imports only Foundation. Logic goes there, with tests, so it runs on Linux.
- `WebEngine` wraps WebKit. `BrowserUI` is AppKit and SwiftUI. Features never import each other.
- Swift 6 language mode, strict concurrency. UI and WebKit code is `@MainActor`.
- UI strings in English through `String(localized:)` / `LocalizedStringKey`; translations come from a String Catalog.
- No new third-party dependency without a reason written in the PR.

## Checks

- `cd Packages/BrowserCore && swift test` (Linux or Mac).
- CI builds the app on macOS only when `App/`, `Packages/` or `project.yml` change. Keep macOS runs few: the repo is private and macOS minutes are limited.
