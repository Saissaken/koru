# Mac browser chrome and sidebar research (Arc, Dia, Zen, Safari 26)

December 2026. Facts come from the linked sources and from how these browsers have behaved in public releases. Lines marked *(unverified)* rest on observed behavior and no source confirms them. Check those in the app before copying them.

## Arc (The Browser Company, Chromium)

**1. Window chrome**
- There is no toolbar above the page. The traffic lights, sidebar toggle, back, forward and reload share one row at the top of the sidebar. The URL field sits just below that row, inside the sidebar. ([TidBITS](https://tidbits.com/2023/05/01/arc-will-change-the-way-you-work-on-the-web/), [Sweet Setup](https://thesweetsetup.com/first-look-arc-browser/))
- The web page is a rounded, inset card with a thin frame. The top uses about 8–10 pt of frame and no title bar. ([Blake Crosley, Arc design guide](https://blakecrosley.com/guides/design/arc))
- With the sidebar hidden (⌘S), the page fills the window edge to edge. Traffic lights and controls appear only while the sidebar peeks. ([Arc Help: hide the sidebar](https://resources.arc.net/hc/en-us/articles/25619487530519-How-Do-You-Hide-the-Sidebar), [Find focus](https://start.arc.net/find-focus))
- Full screen shows no black band at the top. The page uses all the vertical space and the sidebar slides in from the left edge.

**2. Sidebar**
- From top to bottom: the controls row, the URL field, a Favorites grid of icons (⌘1–9), Pinned tabs and folders, then a "+ New Tab" row directly above the unpinned "Today" tabs. Because that row sits above the scrolling list, it is always visible. ([TidBITS 1.0](https://tidbits.com/2023/07/27/innovative-web-browser-arc-reaches-1-0-release/))
- Clicking a Favorite or Pinned tab switches to the tab it already has and never duplicates it. Navigating away from a pinned URL shows a "back to pinned URL" affordance.
- Favorites, pinned tabs, today tabs and folders all reorder by drag and drop. A tab can also be dragged between sections and Spaces.
- The Spaces switcher is a row of icons at the bottom of the sidebar. A two-finger swipe on the sidebar moves between Spaces, and each Space can map to a profile. ([Master multitasking](https://start.arc.net/master-multitasking))
- Unpinned tabs are archived automatically after 12 hours by default (configurable).
- When the sidebar is hidden, hovering the left edge shows it as an overlay.

**3. Command bar (⌘T / ⌘L)**
- ⌘T opens a centered command bar with the cursor already in the field. It searches open tabs ("Switch to tab"), history, pinned and favorite tabs, and commands. A suggestion offers to complete the typed text. ([Arc Shortcuts](https://resources.arc.net/hc/en-us/articles/20595231349911-Shortcuts), [How-To Geek](https://www.howtogeek.com/888738/ways-arc-transforms-your-web-browser-experience/), [Hongkiat shortcuts](https://www.hongkiat.com/blog/arc-browser-keyboard-shortcuts/))
- ⌘L opens the same bar to edit the current URL. "Little Arc" (⌘⌥N) is a small floating window for quick lookups.

**4. Feel / detail**
- Springy animations on sidebar show and hide, tab moves and Space switches. Space colors tint the whole frame. ([Blake Crosley](https://blakecrosley.com/guides/design/arc))
- Force Touch trackpads give a haptic tick while dragging tabs, when a dragged item snaps into a slot or section, and when switching Spaces. In AppKit this is `NSHapticFeedbackManager.defaultPerformer.perform(.alignment / .levelChange, performanceTime: .now)`. ([Apple: NSHapticFeedbackManager](https://developer.apple.com/documentation/appkit/nshapticfeedbackmanager.md), [Apple HIG: Playing haptics](https://developer.apple.com/design/human-interface-guidelines/playing-haptics.md), [Inverse review](https://inverse.com/gear/arc-web-browser-the-browser-company-josh-miller))
- Sounds: hardly any. Arc relies on motion and haptics *(unverified)*.

**5. Site info, quit, gestures, user agent**
- Clicking the site area of the URL field (or the "…" menu) opens a site control panel. It holds permissions (camera, microphone, location, notifications), the ad and tracker blocking toggle, Boosts, the link to copy, and the connection security status. ([hi-network: Arc site settings](https://hi-network.com/arc-browser-lets-you-control-individual-site-settings-heres-why-i-love-this-feature.html), [Arc release notes](https://start.arc.net/release-notes))
- Quit: Arc can require holding ⌘Q or confirming before it quits, similar to Chrome's "Warn before quitting" *(unverified)*. ([MacStories: Chrome warn before quit](https://macstories.net/?p=21033))
- Swipe back and forward in the page follows the macOS trackpad setting "Swipe between pages". A swipe on the sidebar switches Spaces.
- User agent: Arc sends the stock Chrome UA, so sites see it as current Chrome.

## Dia (The Browser Company, Chromium; Atlassian since 2025)

**1. Window chrome**
- Launched in June 2025 with horizontal tabs and an address bar on top, in the Chrome style. ([TidBITS launch](https://tidbits.com/2025/06/20/dia-browser-debuts-with-contextual-ai-chat-but-arc-users-feel-left-behind/), [Viget first impressions](https://www.viget.com/articles/the-dia-ai-browser/))
- With vertical tabs on, the traffic lights and navigation controls sit at the top of the left sidebar, close to Arc's layout. ([AlternativeTo](https://alternativeto.net/news/2025/7/vertical-tabs-and-faster-sidebar-interaction-now-available-in-dia-browser), [TestingCatalog](https://www.testingcatalog.com/dia-browser-to-bring-back-vertical-tabs-in-upcoming-update))

**2. Sidebar**
- Vertical tabs arrived in July 2025. In November 2025 Dia added "Arc's greatest hits": the sidebar, pinned tabs, split view, picture-in-picture and more. ([TechCrunch](https://techcrunch.com/2025/11/03/dias-ai-browser-starts-adding-arcs-greatest-hits-to-its-feature-set), [9to5Mac](https://9to5mac.com/2025/11/03/dia-browser-gets-arc-features/))
- The AI chat panel docks on the right, separate from the tab sidebar.

**3. Command bar / new tab**
- New tab and the URL bar form one smart field that mixes search, history, open tabs and an AI chat answer. Typing a question routes it to the assistant. ([TechRadar](https://www.techradar.com/computing/artificial-intelligence/ai-comes-to-the-url-with-a-new-web-browser-that-answers-you-back))

**4–5. Feel, site info, user agent**
- The look is calmer and closer to stock Chromium than Arc, with fewer flourishes.
- Site info and the lock popover are Chromium's ("Connection is secure", certificate, site settings).
- User agent: stock Chrome UA.

## Zen Browser (Firefox / Gecko)

**1. Window chrome**
- With the sidebar layout, the traffic lights, back, forward, reload and sidebar toggle sit at the top of the sidebar. A "single toolbar" option moves the URL bar into the sidebar as well. ([Zen docs: welcome](https://docs.zen-browser.app/welcome-to-zen), [OMG! Ubuntu](https://www.omgubuntu.co.uk/2025/08/zen-browser-is-what-mozilla-firefox-should-be?noamp=mobile))
- Compact Mode hides the sidebar and toolbar. Both come back when the pointer touches the edge, so the page gets the full window. ([Zen docs: Compact Mode](https://docs.zen-browser.app/user-manual/compact-mode))
- The page area is a rounded card with a small margin, as in Arc.

**2. Sidebar**
- "Essentials" is a grid of icons at the top, like Arc's Favorites. Below it are pinned tabs and then normal tabs, with a "+ New Tab" button. An option puts that button above the list. ([Zen welcome](https://zen-browser.app/welcome/), [Supasidebar guide](https://supasidebar.com/blog/zen-browser-features-guide-2026))
- Workspaces appear as icons at the bottom of the sidebar and can be swiped between. Each one can bind to a Firefox container. ([DeepWiki: workspaces](https://deepwiki.com/zen-browser/desktop/3.1-workspaces-system))
- Tabs, essentials and workspaces all reorder by drag and drop. Split View and Glance (a link preview overlay) are built in. ([Wikipedia](https://en.wikipedia.org/wiki/Zen_Browser))

**3. Command bar / new tab**
- ⌘T focuses the Firefox URL bar right away. It searches history, bookmarks and open tabs ("Switch to Tab"), and its "@" shortcuts narrow results to tabs, bookmarks or history. ([Zen shortcuts](https://docs.zen-browser.app/user-manual/shortcuts))

**4. Feel**
- Smooth CSS animations, with themes and mods for customization. No haptics: Gecko does not use `NSHapticFeedbackManager` for tabs, and Firefox users have asked for haptics. ([Mozilla Connect: haptics idea](https://connect.mozilla.org/t5/ideas/add-haptic-feedback-when-performing-history-swipe-gesture-on/idi-p/35403))

**5. Site info, quit, gestures, user agent**
- The lock opens Firefox's Site Information panel: connection security, certificate viewer, permissions and tracking protection. ([Mozilla: Site Information panel](https://support.mozilla.org/en-US/kb/site-information-panel/revision/218528))
- Quit confirmation comes from Firefox's "Confirm before quitting with ⌘Q" setting. ([Mozilla support](https://support.mozilla.org/en-US/questions/1184749))
- Swipe back can be turned off with the about:config flags. ([Zen about:config flags](https://docs.zen-browser.app/guides/about-config-flags))
- User agent: Firefox's UA, with macOS reported as 10.15. ([Bugzilla 1679929](https://bugzilla.mozilla.org/show_bug.cgi?id=1679929))

## Safari 26 (macOS 26 Tahoe, Liquid Glass)

**1. Window chrome**
- The toolbar is a Liquid Glass bar and the page scrolls underneath it. ([MacRumors: Safari 26](https://www.macrumors.com/guide/ios-26-safari-features/), [iGeeksBlog](https://www.igeeksblog.com/safari-ios-26-macos-tahoe-features/))
- Safari 26.0 dropped the Compact tab layout and macOS 26.4 brought it back. In Compact layout, the traffic lights, sidebar button, back and forward, and the tabs, each with the active tab's address in it, all share one row, which saves a whole toolbar's height. ([MacRumors 26.4](https://www.macrumors.com/2026/02/16/macos-tahoe-26-4-compact-tab-bar/), [9to5Mac](https://9to5mac.com/2026/02/16/macos-tahoe-26-4-and-ipados-26-4-add-compact-tab-bar-in-safari/), [SlashGear](https://www.slashgear.com/1981527/safari-best-feature-removed-in-macos-tahoe-ipados-26))
- In full screen the toolbar hides and comes back when the pointer reaches the top edge. The page fills the screen.

**2. Sidebar**
- The sidebar holds Tab Groups, Profiles, Shared with You, Bookmarks and the Reading List. It is not a vertical tab list: tabs stay horizontal.
- Tabs reorder by drag and pinned tabs sit at the left of the tab bar. A profile appears on its window's toolbar.

**3. Smart Search field (⌘T / ⌘L)**
- ⌘T opens a new tab with the Smart Search field focused. Suggestions include open tabs ("Switch to Tab"), bookmarks, history, iCloud Tabs and search suggestions, and the top hit is filled in inline.

**4. Feel**
- Liquid Glass materials and native AppKit animations. Haptic alignment ticks appear where AppKit gives them for free, such as in toolbar customization.

**5. Site info, quit, gestures, user agent**
- Clicking the lock (or the page-settings button) shows connection security with "Show Certificate" (the standard certificate sheet), plus per-site settings: camera, microphone, location, pop-ups and Reader. Safari keeps this in Settings > Websites rather than a big popover.
- Quit: Safari has no quit confirmation by default. ([flaviocopes](https://flaviocopes.com/safari-warn-before-quit.md))
- Swipe between pages follows System Settings > Trackpad > More Gestures. In WebKit this is `allowsBackForwardNavigationGestures`, which an app can switch per web view. ([WebKit bug 149015](https://bugs.webkit.org/show_bug.cgi?id=149015))
- User agent: `Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.x Safari/605.1.15`. The OS version is frozen at 10_15_7 and only `Version/` follows the Safari release. ([Niels Leenheer: Safari 26 UA](https://nielsleenheer.com/articles/2025/the-user-agent-string-of-safari-on-ios-26-and-macos-26/), [Evil Martians](https://evilmartians.com/chronicles/how-to-detect-safari-and-ios-versions-with-ease), [WebKit bug 216593](https://bugs.webkit.org/show_bug.cgi?id=216593))
- A bare `WKWebView` sends this string without `Version/… Safari/…`. Apps add those parts through `applicationNameForUserAgent` or `customUserAgent`. A hard-coded `Version/18.4` makes sites call the browser out of date.

## Cross-cutting WebKit notes for Koru

- **Back/forward after relaunch:** WebKit keeps a tab's history in `WKWebView.interactionState` (macOS 12+). Saving it with each tab and restoring it on relaunch brings back the full back/forward list, which is what Safari does. ([Apple: interactionState](https://developer.apple.com/documentation/webkit/wkwebview/interactionstate.md), [firefox-ios: history restoration](https://www.github.com/mozilla-mobile/firefox-ios/wiki/History-Restoration-in-WKWebView-(and-Error-Pages)))
- **Haptics:** use `NSHapticFeedbackManager` with `.alignment` when an item snaps into a new slot during a drag and `.levelChange` when it crosses a section (Favorites, Pinned, Today) or switches Spaces. In SwiftUI the same exists as `.sensoryFeedback(.alignment / .levelChange)`. ([SensoryFeedback.alignment](https://developer.apple.com/documentation/swiftui/sensoryfeedback/alignment.md), [AlignmentGuides sample](https://developer.apple.com/library/archive/samplecode/AlignmentGuides/Introduction/Intro.html))

## What Koru should take

- **No top bar (Arc and Zen layout).** Use a full-size content view with a transparent, hidden title bar. Put the traffic lights, sidebar toggle, back, forward and reload in one row at the top of the sidebar. The page becomes a rounded inset card that reaches the top of the window. With the sidebar hidden, the page goes edge to edge and the sidebar peeks on hover at the left edge. Full screen must not leave a black band.
- **Sidebar order:** controls row, URL field, Favorites grid, Pinned, a pinned "+ New Tab" row, the scrolling tab list, then Spaces and profiles at the bottom. Clicking a Favorite or Pinned item switches to its tab and never opens a copy.
- **Drag and drop everywhere:** tabs, favorites, pinned items, folders and profiles. Use a spring animation for reorders, an `.alignment` haptic on each slot change and a `.levelChange` haptic when crossing sections. Drags in the sidebar must never start a window drag or select text in the page.
- **⌘T is a command bar with the field already focused.** It ranks open tabs ("Switch to Tab"), then favorites and pinned items, then frequently or recently visited history, then commands, and fills in the best match inline as Safari and Arc do.
- **Native macOS 26 look:** a Liquid Glass sidebar (`NSGlassEffectView` / `.glassEffect`), SF Symbols, system accent color, and Settings laid out like System Settings (grouped forms, `NavigationSplitView`). Do not draw custom chrome where AppKit already provides it.
- **Site info popover from the lock:** connection security, a "Show Certificate" button that opens `SFCertificatePanel` with the `SecTrust` data, per-site permissions, and a content blocker toggle. Clicking the lock must not select the URL text. Show a clear error page for failed loads and web content crashes (`webViewWebContentProcessDidTerminate`) instead of a blank view.
- **Settings for Arc-style options:** "Confirm before quitting with ⌘Q" (on by default, or hold ⌘Q to quit) and "Swipe between pages" (`allowsBackForwardNavigationGestures`). Save `interactionState` with each tab so history survives a relaunch.
- **Honest, current user agent:** send Safari's own format with `Version/` read from the installed Safari or WebKit version, never a hard-coded string. Offer an optional "present as Chrome" switch per site, built from the current Chrome stable version, for sites that block Safari.
