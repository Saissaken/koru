<img src="docs/brand/icon-preview.svg" width="96" alt="Koru icon">

# Koru

**A quiet browser for Mac.** Fast, light and minimal. Native Swift on the WebKit that ships with macOS.

> Early work in progress.

**Website and docs:** [saissaken.github.io/koru](https://saissaken.github.io/koru/) · [Download](https://saissaken.github.io/koru/#download) · [Journal](https://saissaken.github.io/koru/journal/)

## Principles

- **The page is the app.** Tabs live in a sidebar you can hide. No buttons everywhere.
- **Native.** Swift 6, AppKit and SwiftUI, WebKit. No Chromium, no Electron.
- **Private.** No account, no telemetry.
- **Small core, optional features.** See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
- **Brand.** Name, icon, colours and voice: [docs/BRAND.md](docs/BRAND.md).
- **Measured in the open.** Speedometer, JetStream, MotionMark, memory and energy against Safari, Chrome, Firefox, Edge, Brave, Arc, Dia, Zen and more, every week: [docs/BENCHMARKS.md](docs/BENCHMARKS.md).
- **Everything from the keyboard or an agent.** Every action is a command in ⌘T, and soon over MCP and the `koru` command line. See [docs/COMMANDS.md](docs/COMMANDS.md), [docs/FEATURES.md](docs/FEATURES.md) and [docs/BACKLOG.md](docs/BACKLOG.md).

## Install

```sh
brew tap saissaken/koru https://github.com/Saissaken/koru
brew install --cask koru
```

Koru then updates itself. Every build has one number (Koru 21, Koru 22…). Pick **Nightly** (each build as soon as it's made) or **Stable** (builds picked after testing) in Settings › Updates, or with ⌘T "Update Channel".


## Build

Stable builds run on Apple silicon and Intel Macs; nightlies on Apple silicon only. Building requires macOS 15.4+, Xcode 16.3+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
xcodegen generate
open Koru.xcodeproj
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
| ⌃Tab, ⌥⌘↓ ⌥⌘↑, ⌘1…⌘9 | Switch tabs: recent, next and previous, by position |
| ⌘[ ⌘] ⌘R | Back, forward, reload |
| ⌘⇧R | Reader mode |

## License

[Apache-2.0](LICENSE)
