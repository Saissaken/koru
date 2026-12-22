## Search by meaning

- ⌘T also finds pages by what they're about, not only by the words in their title or address:
  "that article about sleep and memory" finds it even if the title says "The science of rest".
  A search in Spanish can find a page in English and the other way round.
- Related pages arrive a moment after the other lines, under them, marked with a sparkle, so the
  line you're on never moves. At most three; an open page shows as its tab.
- How: when a page finishes loading, Koru reads its title, description and the start of its main
  text (never a page with a password field) and keeps a fingerprint of its meaning in
  `SemanticIndex.bin`, per profile, on this Mac only. Pages already in history, and open tabs
  history doesn't have (it was cleared, or forgot them), are added by title; an open tab found by
  meaning shows as its tab. Private windows are never indexed.
- The fingerprints come from Apple's on-device language models (Natural Language: the contextual
  model for Latin-script languages, or the sentence model while macOS fetches it). Nothing leaves
  the Mac. The model loads when ⌘T opens and is let go after a few idle minutes.
- Ranking mixes meaning and words: vectors are compared after taking out what all pages share
  (centered cosine), and the query's rare words that a page has (title first) add to its score.
  On the English and Spanish test set it shows the right page for 14 of 25 queries worded unlike
  the page (plain vectors: 6) and nothing at all for 10 of 10 unrelated queries: when it isn't
  sure, it stays quiet.
- Indexing runs in the background only while the Mac is plugged in, or idle for a minute on battery
  without Low Power Mode, and never while it runs hot. Typing in ⌘T never waits for it.
- Settings › General › Search by meaning (on by default), or `search.meaning`. Turning it off
  deletes every profile's index; clearing history clears it too. `search.meaningStatus` tells
  agents what's indexed and why indexing waits.
- Quality is measured on every macOS benchmark run with fixed English and Spanish pages
  ([PERFORMANCE.md](../PERFORMANCE.md)).
