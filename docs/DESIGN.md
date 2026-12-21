# Design guide

Koru should look and feel like an app Apple ships today: System Settings, Safari, Finder on
macOS 26 and later. Minimal, calm, and careful about detail. When in doubt, do what AppKit and
SwiftUI do by default, and look at how Apple's own apps solve it before drawing anything.

See also: [research/BROWSERS.md](research/BROWSERS.md) (how Arc, Dia, Zen and Safari do it).

## Rules

1. **Native first.** Use system controls, `NavigationSplitView`, `Form(.grouped)`, toolbars,
   menus, sheets and popovers. Don't imitate them with custom views: imitations don't get
   Liquid Glass, accessibility or future system changes.
2. **Built with the newest SDK.** Liquid Glass only appears when the app is built with the
   macOS 26 SDK or later. CI and releases build on `macos-26`; the smoke test fails otherwise.
   The deployment target stays older, so glass code sits behind `#available(macOS 26, *)`.
3. **Glass for things that float.** The command bar, floating cards and popovers use
   `floatingGlass(in:)` (`BrowserUI/Glass.swift`): `glassEffect` on macOS 26, a translucent
   material before. Never stack glass on glass; group nearby glass with `GlassEffectContainer`.
   Page content is never glass.
4. **The page fills the window.** No permanent toolbar above the page. Window buttons, back,
   forward and reload share the sidebar's top row. In full screen there's no empty band.
5. **Undo, not "Are you sure?".** Anything Koru can put back happens at once and shows an Undo
   toast for 5 seconds (`showUndoToast`, `BrowserUI/ToastView.swift`); ⌘Z undoes it too. That
   covers clearing downloads now, and closing several tabs, Clean Up and deleting a folder when
   they land. Only what can't be undone, like clearing website data or deleting a profile, asks.

## Materials

| Surface | Material |
|---|---|
| Window background behind the sidebar | `NSVisualEffectView`, `.sidebar`, behind window |
| Page | a card with `PageArea.cornerRadius`, inset `BrowserLayoutView.cardInset` |
| Command bar, What's New, popovers | `floatingGlass(in:)` |
| Feature cards (on-device AI answers) | `floatingGlass(in:)`; while working, `IntelligenceGlow` on the edge (Apple Intelligence's colors, turning) |
| Sidebar controls: address pill, favorite tiles, active profile, Restart to Update | `controlGlass(in:tint:fallback:)`, interactive |
| Settings | system `NavigationSplitView` and grouped `Form`, nothing custom |
| Library, Task Manager | unified toolbar (Liquid Glass on macOS 26) holding their controls and search; content runs under it |

## Shape and spacing

- Corner radii come from `CornerRadius` in `Glass.swift` (floatingPanel, card, tile, row, small,
  page): rounder on macOS 26, as the system is. Always `style: .continuous`. Only an icon's radius
  is worked out from its size (25%).
- 8 pt grid. Sidebar rows are 32 pt high, 8 pt horizontal padding, 2 pt apart.
- Settings pane icons: SF Symbol in white on a colored square (radius 25% of its size, thin light
  edge). 22 pt in the sidebar, 64 pt in the pane header.

## Type and color

- System font only, at system sizes: 13 pt for sidebar and rows, 22 pt bold for Settings pane
  titles, `.secondary` for anything that explains.
- Text uses text styles (`.body`, `.callout`, `.subheadline`, `.caption`, …), not
  `.system(size:)`; a fixed size is only for a glyph in a fixed frame, and never under 10 pt
  (SwiftLint's `tiny_font_size` fails it).
- System colors and the user's accent color. No custom brand colors in the chrome.
- Every view works in Light and Dark mode and with Increase Contrast and Reduce Transparency.
  A selected or hovered fill is `RowHighlight`, or gets `contrastEdge(in:)`: with Increase
  Contrast it has an edge, never a faint fill alone.
- Shortcut hints are never typed into text: read them with `shortcutSymbols(for:)` (or
  `commandBarKeys`), so they follow a rebinding.

## Motion and haptics

- Short, quiet animations: 0.15–0.25 s, ease or a soft spring. Respect Reduce Motion.
- Dragging tabs, favorites and profiles gives a trackpad tick on each new slot
  (`.alignment`) and when crossing sections (`.levelChange`), through `sensoryFeedback` or
  `NSHapticFeedbackManager`.
- No sounds.
- Text that streams in (AI answers) fades in word by word, rising out of a slight blur, with
  `StreamingText`; never pops. Cards grow out of their corner (`cardBloom`) and their height
  follows the text smoothly. Anything that loops (the glow, the "Reading…" shimmer) runs on a
  `TimelineView` that pauses when it isn't needed and stands still with Reduce Motion.

## Words

- English in the code, translated through the String Catalog. Short, plain, sentence case.
  Buttons say what they do ("Delete Profile", not "OK").
