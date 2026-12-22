# Architecture

See also: [DESIGN.md](DESIGN.md) (look and feel), [features/](features/) (what exists), [COMMANDS.md](COMMANDS.md) (every action), [BACKLOG.md](BACKLOG.md) (what's next).

A fast, minimal and secure browser for Mac. This document is the reference for anyone, person or agent, writing code here.

## Principles

1. **Small core, pluggable features.** The core is the minimum needed to browse. Everything else is a module that can be removed without breaking anything.
2. **The page fills the window.** No permanent buttons. Actions live in the command bar, in shortcuts and in Settings.
3. **Everything is a command.** Each action is declared once and reachable from the command bar, by agents over MCP and from the `koru` command line. See [COMMANDS.md](COMMANDS.md).
4. **Native.** Swift 6, AppKit for the window, SwiftUI for Settings and small views. Engine: the system WebKit (`WKWebView`).
5. **No telemetry, no account, no server of our own.**
6. **Logic testable without a Mac.** The model and its rules don't import AppKit or WebKit, so their tests run on Linux and in CI.

## Layers

```
┌──────────────────────────────────────────────┐
│ App (Xcode target, thin)                     │  wires everything, registers features
├──────────────────────────────────────────────┤
│ UI: Window · Sidebar · CommandBar · Settings │  AppKit / SwiftUI
├──────────────────────────────────────────────┤
│ Features (optional modules)                  │  AdBlock, DarkPages, Split, MCP...
├──────────────────────────────────────────────┤
│ WebEngine (WebKit adapter)                   │  WKWebView, data stores, scripts
├──────────────────────────────────────────────┤
│ BrowserCore (pure Swift)                     │  model, state, commands, events
└──────────────────────────────────────────────┘
```

Dependency rule: each layer only knows the layers below it. **The core never imports a feature. A feature never imports another feature.** They talk through events and extension points.

## Packages

| Package | Contents | Imports |
|---|---|---|
| `BrowserCore` | `Tab`, `TabList`, `AddressInput`, `SearchEngine`, `BrowserSettings`, `JSONFileStore`; `Profile`, `Favorite`, `Hibernation`, `CommandCatalog` (every command); later `Space`, `EventBus` | Foundation only |
| `AdBlockRules` (in the BrowserCore package) | the ad blocker's rules: EasyList to WebKit content rules (`FilterListConverter`, `ContentBlockerJSON`), the lists it downloads and the blocked-request estimate. Only the AdBlock feature links it; tested on Linux with the core | BrowserCore, Foundation |
| `IconDecoding` | the protocol of the `IconDecoder` XPC service, which decodes site icons in its own sandbox (no network, no files) | BrowserCore, CoreGraphics |
| `WebEngine` | `PageController` (wraps one `WKWebView`), one `WKWebsiteDataStore` per profile, script and content-rule injection, snapshots for hibernation | BrowserCore, WebKit |
| `BrowserUI` | `BrowserModel` (the root) with `ProfileStore` (profiles and each open profile's `ProfileSession`) and `AgentController` (apps allowed to control Koru and what agents do; `AgentServer` and `RemoteAgentServer` depend on it alone), windows (a `WindowState` each: the profile it shows; commands act on the window in front, see [features/windows.md](features/windows.md)), sidebar, address field, command bar, favorites grid, Settings | BrowserCore, WebEngine, AppKit, SwiftUI |
| `FeatureKit` | the `BrowserFeature` protocol and the extension points (added with the first feature) | BrowserCore, WebEngine |
| `Features/<Name>` | one folder and one target per feature | BrowserCore, WebEngine, FeatureKit |

## Core (always present)

1. **Window and sidebar.** Sidebar on the left or right (a setting). Shown and hidden with ⌘S, later also by pushing the pointer to the edge.
2. **Tabs.** One `PageController` per tab, created only when the tab is first shown. Lifecycle: `active → background → hibernated`.
3. **Hibernation.** A tab unused for N minutes (setting, default 15) keeps a snapshot and releases its `WKWebView`. It's rebuilt and reloaded when you come back. Tabs playing sound or holding a half-filled form are never hibernated.
4. **Command bar (⌘T / ⌘L).** Searches open tabs, favorites and history, opens addresses and runs web searches. Features add their own commands.
5. **Profiles.** Each profile has its own `WKWebsiteDataStore(forIdentifier:)`, so cookies and sessions are fully separate.
6. **Favorites grid.** Tiles above the tab list, per profile.
7. **Native Settings.** Each feature contributes its own section.
8. **Export and backup.** Export a profile to a file and import it on another Mac. No sync service.
9. **Passwords and passkeys.** See "Known risks".

## How a feature plugs in

**Planned design ([AR-10](ARCHITECTURE_REVIEW.md)).** `FeatureContext`, `static var id`, `events`, `page.navigationPolicy`
and `sidebar.sections` don't exist yet; `commands`, `settings`, `storage` and the page points do, under the names in
"Today the protocol has" further down.

```swift
@MainActor
public protocol BrowserFeature: AnyObject {
    static var id: String { get }              // "adblock"
    var displayName: String { get }
    var isEnabledByDefault: Bool { get }

    func register(in context: FeatureContext)  // called once at launch
}
```

`FeatureContext` exposes extension points only, never the UI or internal state:

| Extension point | Purpose |
|---|---|
| `commands` | add commands to the command bar and shortcuts |
| `settings` | add a Settings section (a SwiftUI view) |
| `page.userScripts` | inject JavaScript into pages, in the feature's own content world |
| `page.contentRules` | compiled WebKit content blocking rules |
| `page.navigationPolicy` | decide where a link goes (profile, space, blocked) |
| `events` | observe `tabOpened`, `tabClosed`, `navigationFinished`, `profileChanged`, ... |
| `sidebar.sections` | add a section to the sidebar |
| `storage` | the feature's own data, in a folder per feature and profile |
| `pageContent(for:tabID:)` | a tab's main text, selection and language (the agent's tab for agents) |
| `present(_:)`, `dismiss(_:)` | a `FeatureCard` over the page: the feature fills it in, BrowserUI draws and animates it |

Today the protocol has `install(in:)` for scripts, script message handlers and content rules, through a
`FeaturePageContent` that only adds (and takes away the feature's own rule lists), so a feature never gets the
profile's `WKUserContentController` and can't remove what Koru or another feature added (synchronous: a
profile is emptied and filled in one step, so no page is made while it's half filled), `attach(to:)` for a small
`FeatureHost` (current address, reload, reinstall, a storage folder, running a script in the current
page or in every loaded page, in the feature's world, a badge by the address), `commands` for the
descriptors a feature declares itself (the browser adds them to its catalog, and MCP reads that live catalog,
so a feature that's gone takes its tools with it; the ad blocker's are in `AdBlockRules`, the other features'
are still in `BuiltInCommands.swift`), `commandIDs` plus `run(_:)` for the commands it runs, and `settingsToggles` for on/off
choices shown under the feature in Settings, each one a command. A feature can also
configure each new page (`configure(_:profileID:)`), follow a profile's tabs (`pagesDidChange(in:)`
with `FeatureHost.pages(in:)`, `openTab`, `selectTab`, `closeTab`, `load`, `wake`), give ⌘T a
choice per item (`commandChoices(for:)`), add a section to a Settings pane (`settingsPane`, `settingsView()`: shown at
the end of that pane while the feature is on; the panes themselves are Koru's) and keep files apart per profile
(`FeatureHost.storageDirectory(featureID:profileID:)`, inside the profile's folder).

Features are registered in a single file, `App/Features.swift`. Removing a feature means deleting its line and its folder; the rest still builds. Every feature can be turned off in Settings. Turned off, it injects nothing and observes nothing.

## Planned features and where they plug in

| Feature | Main extension point |
|---|---|
| Split view | `sidebar.sections` + a content layout provided by BrowserUI |
| Ad blocking | `page.contentRules` |
| Dark pages (built) | `install(in:)` adds Dark Reader in its own content world; `settingsToggles` for its setting; `runInEveryPage` updates open pages |
| Cookie banners (built) | `install(in:)` adds Autoconsent in its own content world, with a message handler there |
| Sites that always open in a profile (built, in the core: `SiteProfileRules` + `PageController.opensLinkElsewhere`) or space | `page.navigationPolicy` |
| Spaces inside a profile | `sidebar.sections` + `storage` |
| Chrome extensions (built) | `configure(_:profileID:)` sets each page's `WKWebExtensionController` (one per profile); `pagesDidChange(in:)` and `FeatureHost.pages(in:)` keep its tabs current; `settingsPane` fills Settings › Extensions |
| Agent profile + MCP | every command is an MCP tool ([COMMANDS.md](COMMANDS.md)); a profile flagged for agents |
| Reader mode (built) | `commandIDs` + `FeatureHost.evaluateInCurrentPage` runs Readability in its own content world |
| Per-site controls | `commands` + `storage` + `page.navigationPolicy` |
| Mini player, Now Playing | `events` + `sidebar.sections` |
| On-device AI (built: `PageAssistant`) | `pageContent` + `present`; Apple's Foundation Models, weakly linked, behind `#available(macOS 26, *)`; `OnDeviceModel` in FeatureKit says whether it can run |

If a new feature fits no extension point, first add a small, generic point to `FeatureKit`, then the feature.

## Data

```
~/Library/Containers/<bundle id>/Data/Library/Application Support/<bundle id>/
  Settings.json
  Session.json              # open tabs (moves under Profiles/ with profiles)
  Profiles.json
  Downloads.json            # the downloads panel's list (files live in ~/Downloads)
  Features/<feature-id>/... # a feature's files shared by every profile
  Shortcuts.json            # keyboard shortcuts the user changed (the rest are defaults)
  Profiles/<profile-id>/
    Session.json            # open tabs and each window's selection (compact JSON, written off the main thread)
    TabHistory/<tab-id>.bin # each tab's back/forward list, WebKit's own bytes
    History.json            # pages visited (compact JSON, written off the main thread)
    Library.json            # favorites, spaces, pinned tabs
    Permissions.json        # what each site may use (camera, microphone, location, notifications)
    SemanticIndex.bin       # search by meaning: one fingerprint per visited page or open tab, on this Mac only
    Features/<feature-id>/...
```

- Writes are atomic. The model encodes on the main thread and `BackgroundFileWriter` writes the
  bytes off it (one write a file, last one wins); quitting flushes it. Features save their own files
  the same way (`BackgroundFileWriter.shared`); caches built off the main thread are written there
  at once (`writeNow`). A file that can't be read is
  set aside as `<name>.unreadable-<time>.json`, never overwritten; one saved by a newer Koru is
  copied there too before this one saves over it. Each failed write and each file set aside goes to
  `SaveProblems`, which the app logs with `os.Logger` (category "Persistence").
- Files holding a JSON object carry `schemaVersion` (`SavedFileSchema.swift`); a file without it is
  version 1. Older files go through the type's migrations when read.
- WebKit keeps cookies and site data in each profile's data store.
- Export is one archive of the profile folder (without cookies unless asked).

## Security

- App Sandbox and Hardened Runtime.
- Web content already runs in WebKit's separate, sandboxed processes. Engine fixes ship with macOS.
- Each feature's scripts run in their own `WKContentWorld`, isolated from the page.
- The MCP server is off until an app is connected, listens on 127.0.0.1 only and needs a per-app token. Agents work in background tabs, in the active profile or in a profile of their own (Settings › Agents), and can be stopped at any time. They can't read passwords. Details in [COMMANDS.md](COMMANDS.md#security).
- On-device AI uses Apple's local model only: page text never leaves the Mac for it.
- Nothing leaves the Mac except the pages you open, search suggestions (can be turned off), update checks, filter lists when enabled, and ChatGPT's tunnel while it's connected ([COMMANDS.md](COMMANDS.md#chatgpt)).

## Known risks

1. **Passkeys** need the `com.apple.developer.web-browser.public-key-credential` entitlement, which Apple grants by request to Apple Developer Program members.
2. **Apple Passwords**: Safari doesn't share its keychain items with other apps. Path to try: Apple's iCloud Passwords extension through `WKWebExtensionController` and native messaging. Fallback: our own Keychain items.
3. **DRM (Netflix, Spotify)**: WebKit supports FairPlay; some sites check the user agent, so we present as Safari. Test early.
4. **Building** needs a Mac with Xcode. `BrowserCore` tests run on Linux.

## Build, test and release

- `Packages/BrowserCore`: `swift test`, on Linux or Mac.
- Pull requests: Linux core tests, plus a macOS build, signed launch and CLI check when Mac code changes. The smoke test that drives the running app (`-SmokeTest YES`, Debug only) and the app benchmarks run on main every day, or on a branch with `gh api -X POST repos/{owner}/{repo}/actions/workflows/ci.yml/dispatches -f ref=<branch> -F 'inputs[full]=true'`.
- Versions are build numbers: the Release workflow's run number is both `CFBundleShortVersionString` and `CFBundleVersion`.
- Every merge to `main` publishes release `vN` ("Koru N") as a prerelease on the nightly channel and moves the `RELEASE_NOTES.md` lines it shipped under `## N` (a bot commit). The latest 10 nightly-only releases are kept.
- Stable: run the Release workflow with `promote: N`. It marks `vN` as the latest release, writes its notes (everything since the previous stable) rebuilds the same commit for Apple silicon and Intel (nightlies are Apple silicon only, marked `sparkle:hardwareRequirements` arm64 so Intel Macs skip them), replaces the zip, and takes the nightly channel off its appcast item.
- Before promoting, run the Walkthrough video workflow for `N` (`.github/workflows/walkthrough.yml`). It builds `vN`, records the app touring its main features (`-Walkthrough YES`, `Walkthrough.swift`) and attaches `Koru-N-walkthrough.mp4` (titles and chapters), a clean cut for editing and the chapter times to the release. A failed scene fails the run, so it doubles as the end to end test of the release. New features add a scene there.
- Merging: the merge bot (`merge-bot.yml`, `scripts/merge_bot.py`) merges green, up-to-date PRs one at a time and starts the release; `stuck-work.yml` reports what isn't moving in a daily issue.
- Homebrew casks live in `Casks/`.
- Auto-update: Sparkle checks hourly and installs silently. One appcast (`appcast.xml` on the `appcast` branch, read from raw.githubusercontent.com, so it stays off the releases page) holds the latest builds; those not yet promoted carry the `nightly` channel; Settings picks the channel. Updates are EdDSA-signed in CI with the `SPARKLE_ED_PRIVATE_KEY` secret, in `sign.yml` only (`scripts/sparkle_sign.py`).

## Repository layout

```
App/                      # Xcode target: entry point (and later Features.swift)
Packages/
  BrowserCore/            # pure Swift package, tested on Linux
  BrowserKit/             # WebEngine and BrowserUI targets
Casks/                    # Homebrew casks
docs/
project.yml               # XcodeGen
```

## References

- [Zigzag](https://github.com/ZigaoWang/zigzag) (Apache-2.0): a Swift and WebKit browser with many of these features. Useful to read; any copied code keeps its license notice.
- [passkeys.dev for macOS](https://passkeys.dev/docs/reference/macos/)
