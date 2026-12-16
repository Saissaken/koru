# Brand

<img src="brand/icon-preview.svg" width="128" alt="Koru app icon"> <img src="brand/icon-preview-dark.svg" width="128" alt="Koru app icon, dark">

**A quiet browser for Mac.**

## The name

A *koru* is the frond of a fern while it is still curled up and starting to open. In Māori
culture it stands for new life, growth, strength and calm. Koru's mark is an abstract take on
that shape, one line that unfolds. It does not copy or adapt traditional Māori designs, and it
should stay that way.

## Values

- **Native.** Feels made by Apple: Liquid Glass, materials, space, detail.
- **Minimal.** The page is the app. Nothing on screen that doesn't need to be.
- **Fast.** Quick to open, light with a hundred tabs.
- **Engineered.** Swift 6, every action a command, built for agents.
- **Yours.** No account, no telemetry, open source.

## Voice

Calm, clear and short. Plain verbs, no marketing words. Like a well-made tool: sure of itself,
never loud.

- Yes: "Restart to Update." "Koru is up to date."
- No: "Supercharge your browsing experience!"

## Mark and app icon

| File | Use |
|---|---|
| [`App/AppIcon.icon`](../App/AppIcon.icon) | The app icon, an Icon Composer file. Source of truth. |
| [`brand/mark.svg`](brand/mark.svg) | The mark on light backgrounds. |
| [`brand/mark-white.svg`](brand/mark-white.svg) | The mark on dark or green backgrounds. |
| [`brand/icon-preview.svg`](brand/icon-preview.svg), [`-dark`](brand/icon-preview-dark.svg) | Pictures of the icon for docs and the web. Not used by the app. |

The icon follows Apple's [app icon guidelines](https://developer.apple.com/design/human-interface-guidelines/app-icons)
for Liquid Glass: a gradient background and one filled foreground layer (`Assets/frond.svg`,
white, square 1024 canvas, no mask). No shadows, highlights or blur are drawn in: macOS adds
them, and makes the dark, clear and tinted versions. Xcode renders flat images for macOS 15
from the same file.

To change it, open `App/AppIcon.icon` in Icon Composer (Xcode › Open Developer Tool), or edit
`icon.json` and the SVG layer by hand. Keep the line thick: thin lines disappear at 16 px and
don't take the glass.

## Colour

| Name | Hex | Use |
|---|---|---|
| Fronda | `#0F5E45` | Main brand colour, the mark on light |
| Savia | `#34C38F` | Actions, focus |
| Brote | `#9BF0C2` | Accent on dark |
| Night | `#0A1612` | Dark background |
| Mist | `#F4F7F5` | Light background |

The icon background runs from `#2FD08F` to `#0A7350`. Inside the app, use system colours and
materials first; the brand colours are for the icon, the website and moments like onboarding.

## Type

SF Pro (the system font) in the app and on the web, Inter where SF isn't available. SF Mono for
the command line and commands. The wordmark is "koru" in SF Pro Display Bold, tracking −3%.
