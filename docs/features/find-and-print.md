## Find, print and save as PDF

- ⌘F (Edit › Find, ⌘T **Find in Page**, `page.findText`) shows the system find bar at the top of
  the page, which moves down to make room. WebKit searches and highlights as you type. ⌘G and ⌘⇧G
  (`page.findNext`, `page.findPrevious`) go to the next and previous match; Esc or Done closes it.
  `page.findText text=…` fills the bar and answers whether the page has the text, as JSON.
- Agents use `page.findText` with text in their own tab: it selects and scrolls to the match and
  shows no bar. Next and previous are for the find bar only.
- ⌘P (File › Print…, `page.print`) opens the print panel as a sheet on the window. Its PDF menu
  saves paged PDFs. People only: agents can't open panels.
- File › Share… (`page.share`, also in ⌘T) opens the macOS share menu for the page's address at
  the top of the page: Mail, Messages, AirDrop, Notes and more. Blank tabs and Koru's own pages can't be shared.
- A page's own Print button (`window.print()`) opens the same panel. Pages that aren't on
  screen can't open it, and a page can't bring Koru in front of another app to print.
- File › Save as PDF… (`page.savePDF`) saves the whole page as one PDF, through a save panel that
  starts in Downloads, or straight to `path`. Agents may save too, but only inside the Downloads
  folder (a file name, or a path inside it; by default the page's title; a name already taken gets a number):
  a path from an agent could otherwise overwrite any file Koru can reach.
