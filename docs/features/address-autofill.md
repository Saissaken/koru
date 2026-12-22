## Address completion in ⌘T

- Typing in ⌘T fills in the rest of a site you've been to, like Safari: "wiki" shows
  wikipedia.org with "pedia.org" selected. Return opens it, typing on replaces the selected part,
  Delete removes it. The list below still shows what matches the letters you typed, like
  commands and tabs, with the filled-in site first.
- Sites come from your history and open tabs, the most visited first, and only ones that open
  again as you visited them (a site you only reached over http isn't filled in). A site you visit through a
  subdomain counts for the site too, so en.wikipedia.org completes "wiki" as wikipedia.org.
- An address typed in full stays what you typed: "github.com" never fills in to a longer, other
  host such as github.com.example.net or github.company, only to one of its ports or its
  country's site ("google.com" to google.com.ar). A full IP address gets no more digits.
- Type a "/" and it completes a page instead: "github.com/a" fills in the page you visit most there.
- It only fills in while you type at the end: never after deleting, while an input method is
  composing, or with the cursor in the middle. A space ends it, so "wiki cats" still uses the
  `wiki` search shortcut and sentences stay searches.
- Everything stays on the Mac: it uses only your history and tabs and contacts nothing.
