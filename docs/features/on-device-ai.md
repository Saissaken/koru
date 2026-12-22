## On-device AI (Apple Intelligence)

- ⌘T **Summarize Page**, **Translate Page** and **Ask About This Page…** use Apple's on-device
  model (Foundation Models, macOS 26). It's free, needs no key or account, and nothing leaves the
  Mac: the model ships with macOS and runs on its Neural Engine. Koru adds nothing to download.
- Needs a Mac with Apple silicon and Apple Intelligence on. Otherwise the commands don't appear
  in ⌘T, and Settings › Features says why (`ai.status` for agents).
- The answer streams into a Liquid Glass card in the page's top corner. While the model works,
  the card's edge glows in Apple Intelligence's colors and a line says what it's doing ("Reading
  part 2 of 5"); new words fade in as they arrive. Stop, Copy and Close are on the card and in ⌘T
  (`ai.stop`, `ai.copy`, `ai.close`); Esc closes it.
- With text selected, Summarize and Translate work on the selection.
- Long pages: the model reads about 4,000 tokens at once, so a long page is summarized part by
  part, then the notes are combined (up to 12 parts; the card says when it stopped early).
  Translations go part by part and stream in order. Questions get the passages that match them
  best, plus the page's opening.
- Ask: type a question in ⌘T ending in "?" and it's offered as **Ask About This Page**. The card
  keeps a field for follow-ups, which continue the same conversation about that page. Without a
  question the card opens with a field and a few starters.
- Translate goes to your language, or to English when the page is already in yours
  (`ai.translate language=fr` for another).
- The card belongs to its tab: switching tabs hides it, coming back shows it, closing the tab
  stops it. It runs only when asked; at rest it costs nothing.
- Off in Settings › Features (`features.toggle feature=page-assistant`).
