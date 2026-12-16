# How Koru writes

**A quiet browser for Mac.** The Journal sounds like the app: calm, clear and short. It follows
[docs/BRAND.md](../../docs/BRAND.md) and the rules in [website/README.md](../README.md). This page
is for anyone, person or agent, who writes a post.

## Who is talking

A small team that builds a Mac browser and uses it all day. We know the details, we like good
tools, and we say what we don't know. Think of a careful engineer writing to a friend who is
also technical: friendly, direct, never selling.

- **Calm.** No hype, no urgency we didn't earn, no exclamation marks.
- **Plain.** Short sentences and plain verbs. A word a twelve-year-old knows beats a clever one.
- **Honest.** We say where Koru loses, what isn't built yet, and what we haven't measured.
- **Specific.** Shortcuts, commands, numbers with their source, links. Not adjectives.
- **Kind to other browsers.** We compare, we don't mock. The people who made Arc, Safari or Zen
  did good work; we say what they do better.

## How a post is built

1. **First paragraph answers the question** in the title, in two or three sentences. Search
   engines and AI answer engines quote it, and busy readers stop there.
2. **Then the detail**, with `##` headings that are questions or plain labels people search for
   ("How to export your Arc spaces", not "A new chapter").
3. **Show, then tell.** A shortcut, a command or a short `koru` snippet beats a paragraph.
4. **Where Koru stands.** Every post that touches Koru says what works today and what doesn't,
   in a short section or a table.
5. **Sources.** A link for every claim about another product, a news event or a number. Primary
   sources first (release notes, official blogs, the code), then good reporting.
6. **End plainly.** One line on what to do next (try a command, read a doc page, download).
   No "stay tuned", no "let us know in the comments".

Length: 500 to 1,200 words. A tip post can be 300. FAQ front matter (3 to 5 real questions)
for guides and comparisons.

## Words

| Write | Not |
|---|---|
| fast, light, quick to open | blazing, lightning-fast |
| works with, uses | leverages, harnesses |
| we built, it does | revolutionary, game-changing, next-level |
| useful, good | ultimate, best-in-class, world-class |
| easy, simple | seamless, effortless, frictionless |
| try it | unleash, supercharge, unlock |

`website/scripts/journal-check.mjs` fails the build on the words in the right column.

Also:
- American English, sentence case headings, the serial comma.
- "Koru", never "KORU" or "the Koru browser" twice in a row.
- Keys as symbols: ⌘T, ⌥⌘↓. Commands in backticks: `tab.new`.
- Dates as "December 22, 2026". Times with a time zone.
- No first names, no personal stories about real people, nothing about the people who make
  Koru beyond "the Koru team".

## Timely posts

A post about the news has to earn its place:

- It helps a reader who is searching for that news today (what changed, what to do).
- The link to Koru is real: the same problem, the same engine, the same users. If the honest
  link is "we don't do this", say so or skip the story.
- Facts come from at least two independent sources, or one primary source. Rumors stay out.
- No piling on: a shutdown, layoff, outage or security bug is told with care, and the post is
  useful even for someone who will never use Koru.

## Examples

Yes:
> Arc stops working on December 22. If you use Spaces, export them tonight: here is how, and
> here is what Koru can and can't import yet.

> Koru doesn't support Chrome extensions that need background pages yet. 1Password and
> Bitwarden work; here's the list we test.

No:
> Arc is dead. Long live Koru! 🚀

> The fastest, most private browser ever made.
