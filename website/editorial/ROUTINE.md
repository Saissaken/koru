# The daily Journal routine

A scheduled agent runs this every morning (08:23 in Buenos Aires, 11:23 UTC). It needs no
person. Keep it cheap: a few searches, one post, one pull request.

## 1. Fix before you write

- An open pull request with the `journal` label that is failing or conflicting: fix it (merge
  main, fix the check) and stop there for the day if that took the run.
- Today's row in [CALENDAR.md](CALENDAR.md) is already `published`: stop.
- No row for today (the calendar starts later): write only a news post if a story passes the
  bar in step 2, and add its row; otherwise stop.

## 2. Read the news (10 minutes, not more)

Look at the last 48 hours for stories our readers ([AUDIENCE.md](AUDIENCE.md)) care about:

- Hacker News front page and `hn.algolia.com` searches: browser, Safari, WebKit, Arc, Chrome,
  Firefox, Mac, MCP, AI agent.
- Reddit: r/browsers, r/MacOS, r/ArcBrowser, r/apple (top of the day).
- Tech news: The Verge, 9to5Mac, MacRumors, TechCrunch, Ars Technica, The Register.
- Primary sources: webkit.org blog, Safari release notes, Chrome and Firefox release blogs,
  Apple newsroom.
- X and Mastodon only through what the above report; don't quote posts by private people.

Score each story: is it about browsing on a Mac, the web platform, privacy, Arc or AI agents in
the browser, and does a reader searching for it today get something useful from us? Keep the
best one only if the honest link to Koru is real (see "Timely posts" in [VOICE.md](VOICE.md)).

## 2b. Competitors (when a new weekly snapshot lands)

The competitor profiles live in `/mnt/project-files/research/competitors/snapshots/<date>/`
(one per browser, same 43-row matrix). When a folder is newer than `snapshot` in
`website/src/data/competitors.json`:

1. `cd website && node scripts/import-competitors.mjs <new-folder> /mnt/project-files/research/competitors/browsers.md`
   rebuilds the data behind the `/compare/` pages.
2. `python3 -I /mnt/project-files/research/competitors/tools/diff.py <previous-folder> <new-folder>`
   lists what changed. A change that matters to our readers (a competitor ships what Koru
   has, drops a feature, changes price) is a story for step 3.
3. A Journal comparison whose facts changed gets fixed and `updated:` set, in the same PR.

Koru's own column is `website/src/data/koru-matrix.json`: when a post or release note shows a
row changed on main (a feature shipped), update it too.

## 3. Decide

- `timely` row and a story passes: write about the story.
- `timely` row and nothing passes: write the fallback.
- Any other row: write it. If a story is big enough (most of our readers will search for it
  today), also write a short second post about it the same day.
- A planned post depends on something that isn't on main yet (check `docs/FEATURES.md` on
  main): swap it with a later row whose subject is on main, and say so in the status.

## 4. Write

- One file `website/src/content/journal/<slug>.md`, front matter as in
  `website/src/content.config.ts`, `date:` today, tags include the row's kind
  (`timely` posts also get `news`). Comparisons set `compare:`.
- Title 10 to 70 characters, description 50 to 170, both unique (`seo-check.mjs` fails
  otherwise). When the subject allows, answer one of the questions in `growth/prompts.json`
  (once it is on main) in the first paragraph, in the words people ask it: answer engines
  quote those.
- Follow [VOICE.md](VOICE.md). Every claim about Koru checked against `docs/FEATURES.md`,
  `docs/COMMANDS.md` and `RELEASE_NOTES.md` on main. Every claim about anything else linked.
  No number we didn't measure.
- Don't repeat a published post: read the titles in `website/src/content/journal/` first, and
  link to the older post instead.
- Update the row in [CALENDAR.md](CALENDAR.md) (`published: <file>` or `skipped: <why>`), and
  add a row for a second post.
- Fewer than 7 `planned` rows left: add the next 30 days as the calendar says.

## 5. Check and publish

```sh
cd website && npm ci && npm run build && node scripts/seo-check.mjs && node scripts/journal-check.mjs
```

Then one pull request with the `journal` label, title `Journal: <post title>`. The merge bot
merges it when the Pages check is green; the site deploys from main.
