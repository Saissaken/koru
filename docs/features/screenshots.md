## Screenshots

- ⇧⌘2 or ⌘T "Take Screenshot" (`screenshot.capture`) dims the page: drag over an area, or switch
  to Element, hover to highlight one and click it. A small glass control at the top picks Area,
  Element or Full Page; Esc cancels.
- The picture goes to the clipboard as a PNG at the screen's resolution, and "Screenshot Copied"
  shows for a moment. ⌘T "Copy Screenshot of Full Page" (`screenshot.copyPage`) takes the whole
  scrolling page in one go; very long pages are scaled down to stay a reasonable size.
- Agents and `koru` say what to take: `mode=area` with `x`, `y`, `width`, `height` (CSS pixels),
  `mode=element selector=…`, or `mode=page`. They work on the agent's own tab, copy to the
  clipboard too and return the PNG.
