# Mac Browser

A fast, light, minimal browser for Mac. Native Swift on the WebKit that ships with macOS.

> Early work in progress. Working name.

## Principles

- **The page is the app.** Tabs live in a sidebar you can hide. No buttons everywhere.
- **Native.** Swift 6, AppKit and SwiftUI, WebKit. No Chromium, no Electron.
- **Private.** No account, no telemetry.
- **Small core, optional features.** See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Install

```sh
brew tap saissaken/mac-browser https://github.com/Saissaken/mac-browser
brew install --cask mac-browser          # stable
brew install --cask mac-browser@nightly  # every change on main
```

## Build

Requires macOS 15.4+, Xcode 16.3+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open MacBrowser.xcodeproj
```

Core logic tests run anywhere Swift runs, Linux included:

```sh
cd Packages/BrowserCore && swift test
```

## Shortcuts

| | |
|---|---|
| ⌘T | New tab |
| ⌘L | Address bar |
| ⌘W / ⌘⇧T | Close tab / reopen it |
| ⌘S | Show or hide the sidebar |
| ⌃Tab, ⌘1…⌘9 | Switch tabs |
| ⌘[ ⌘] ⌘R | Back, forward, reload |

## License

[Apache-2.0](LICENSE)
