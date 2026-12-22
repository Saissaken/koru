| Id | Arguments | What it does |
|---|---|---|
| `page.reload` | | Reloads the page |
| `page.back` | | Back |
| `page.forward` | | Forward |
| `page.stop` | | Stops loading the page; the sidebar's Stop button (you only) |
| `page.zoomIn` | | Zoom in |
| `page.zoomOut` | | Zoom out |
| `page.actualSize` | | Resets zoom |
| `page.history` | `id?` | A tab's earlier and later pages as JSON, nearest first, with their offsets |
| `page.goToHistory` | `offset`, `newTab?` | Jumps several pages back (negative) or forward; hold or right-click Back and Forward for the list. `newTab`: opens that page in a new background tab instead, like ⌘-click Back or Forward |
| `page.read` | `maxChars?`, `offset?`, `id?` | Title, address and the text a person sees in a tab and its visible frames, a slice at a time, marked as the website's (agents) |
| `page.snapshot` | `maxChars?`, `offset?`, `id?` | Outline of a tab: landmarks, headings, text, and links, buttons and fields with refs (agents) |
| `page.find` | `text?`, `selector?`, `limit?`, `id?` | Elements to act on, each with a `ref` (agents) |
| `page.click` | `ref?`, `selector?`, `text?`, `trusted?`, `id?` | Clicks an element in a tab or its frames, even in the background, with real mouse events where it can (agents) |
| `page.type` | `text`, `ref?`, `selector?`, `field?`, `clear?`, `submit?`, `trusted?`, `id?` | Types into a field, with the Mac's text input where it can; picks an option in a select box (agents) |
| `page.scroll` | `direction?`, `amount?`, `ref?`, `selector?`, `id?` | Scrolls the page, or inside or to an element (agents) |
| `page.screenshot` | `id?` | JPEG of what the tab shows, without bringing it to the front (agents) |
| `page.wait` | `text?`, `selector?`, `gone?`, `timeout?`, `id?` | Waits until words or an element show, or leave with `gone`; without either, until the page has loaded and stopped changing (agents) |
| `page.press` | `key`, `ref?`, `selector?`, `text?`, `id?` | Presses a key or chord like Enter, Tab, ArrowDown or cmd+a in the focused element or the one given (agents) |
| `page.inspect` | | Opens the Web Inspector for the current page (⌥⌘I, you only) |
| `page.console` | `id?`, `level?`, `limit?`, `clear?` | A tab's latest console lines and uncaught errors as JSON (agents: their own tab) |
| `page.network` | `id?`, `type?`, `contains?`, `since?`, `failed?`, `limit?` | A tab's requests with timing, size, cache and status as JSON (agents: their own tab) |
| `page.findText` | `text?`, `id?` | Shows the find bar (⌘F); with `text`, answers whether the page has it (agents: in their tab, no find bar) |
| `page.findNext` | | Next match of the find bar (⌘G) |
| `page.findPrevious` | | Previous match of the find bar (⌘⇧G) |
| `page.print` | | Prints the current page (⌘P, you only) |
| `page.share` | | The share menu for the page's address: Mail, Messages, AirDrop, Notes… (File › Share…, you only) |
| `page.hideElement` | `selector?` | Hides a banner, popup or box on the current site from now on; without a selector you click it on the page, ↑ picks the box around it, Esc cancels (View › Hide an Element…, you only) |
| `page.savePDF` | `path?`, `id?` | Saves the page as a PDF; without a path, a save panel. Agents write inside Downloads only, and never replace a file |
