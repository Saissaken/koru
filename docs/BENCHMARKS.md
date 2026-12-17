# Benchmarks: Koru against other Mac browsers

Koru against every browser reviews compare (Safari, Chrome, Firefox, Edge, Brave, Arc, Dia, Zen,
Helium, Orion, Vivaldi, Opera and DuckDuckGo) and the small Mac browsers people try instead of
Arc (Search, Crest, Nook, Cra, Ardia, Zigzag, YAB, Phi and Meridian), measured the way reviews
measure them: Speedometer 3.1,
JetStream 3, MotionMark 1.3, memory with 40 tabs, and battery. A scheduled workflow runs them every
week on the same macOS machine and publishes the numbers here and on the
[website](https://saissaken.github.io/koru/docs/browser-benchmarks/).

For Koru's own flows (launch, ⌘T, tab switch) and their regression checks, see
[PERFORMANCE.md](PERFORMANCE.md).

## Latest results

The workflow rewrites this section. Don't edit it by hand.

<!-- results:start -->

No run yet. The first scheduled run fills this in.

<!-- results:end -->

## What each number means

| Test | Measures | Better |
|---|---|---|
| [Speedometer 3.1](https://browserbench.org/Speedometer3.1/) | How fast web apps respond: adding to-dos, editing text, drawing charts, in React, Vue, Angular, Svelte and plain JS | higher |
| [JetStream 3](https://browserbench.org/JetStream3.0/) | JavaScript and WebAssembly speed: start-up, throughput and worst cases | higher |
| [MotionMark 1.3.1](https://browserbench.org/MotionMark1.3.1/) | Graphics: how much drawing a page can do and still keep its frame rate | higher |
| Launch | From `open` to a small local page loaded, with the profile of an earlier start: the median of 5 (the first start, with a new profile, is kept as `coldMs` in the JSON) | lower |
| Memory, 40 tabs | Every process the browser started (app, helpers, WebKit or renderer processes), in MB, as Activity Monitor counts memory | lower |
| Energy impact, idle | Activity Monitor's energy impact for those processes, averaged over 2 minutes with the 40 tabs open and nobody touching them | lower |

## How it runs

`scripts/browser-bench/bench.py` (Python, standard library only) does everything:

1. **Suites.** `fetch` clones Speedometer (`release/3.1`), JetStream (`JetStream3.0`) and MotionMark
   (`motionmark-release-1.3.1`) from WebKit's repositories. `run` serves them unmodified from
   127.0.0.1, so the network adds no noise and every browser loads the same files. A small script,
   `reporter.js`, is added to each start page: it presses Start where the suite needs it
   (MotionMark) and posts the final score back to the harness.
2. **Browsers.** Each browser is started with `open`, the way a person starts it, never through
   WebDriver, which changes how some browsers run. Each test gets a fresh start: a new profile
   for Chromium and Firefox browsers, the app's data removed for WebKit ones (Koru, Orion,
   DuckDuckGo), Safari's saved windows ignored. Defaults
   stay as shipped, so Koru's ad blocker is on, as it is for everyone who uses it.
3. **One at a time.** Each browser gets its own runner; its tests run one after another, with nothing else open.
4. **Launch.** The browser starts on a one-line page from the harness, which reports when it has
   loaded. Once with a new profile, then 5 times with the same one, each from fully quit.
5. **Memory and energy.** The 40 public pages in `scripts/browser-bench/tabs.txt` open one by one,
   two seconds apart. After a minute, the memory of every process the browser started is read
   with `top` (the same footprint Activity Monitor shows) three times; the median counts. Then
   `top` samples energy impact every 10 seconds for 2 minutes, and `ps` adds up CPU time. The
   pages are live sites, so these two vary more than the suites from week to week.

```sh
python3 scripts/browser-bench/bench.py fetch --suites /tmp/suites
python3 scripts/browser-bench/bench.py run --suites /tmp/suites --output results.json
python3 scripts/browser-bench/bench.py render results.json     # updates this file and the page
```

`run --browsers koru,safari` picks browsers, `--tests speedometer,memory` picks tests, `--quick`
runs fewer iterations to check the setup, `--warm` starts each browser, waits until it's idle,
then opens the suite in it as a new tab (so Koru's first-launch work, downloading and compiling
its blocking lists, isn't in the score), and `--koru-args "-SkipPageScripts adblock"` leaves page scripts out of Koru
(see `PageScriptSkips.swift`). `serve --suites /tmp/suites` serves the suites so you
can open one by hand in any browser; the score prints in Terminal.

## CI

[`.github/workflows/browser-bench.yml`](../.github/workflows/browser-bench.yml):

- **Every Sunday at 05:37 UTC** and by hand (Actions › Browser benchmarks › Run workflow). One
  job per browser, at most 4 at a time, about 25 minutes each. Each job installs one browser:
  the latest Koru build from Releases, the others with Homebrew (`bench.py install`). A last job
  merges the reports (`bench.py merge`). The browsers are tiers 1 and 2 in `bench.py`
  (`bench.py list --tier 2`): what reviews compare, then small Mac browsers. On the first Sunday
  of each month tier 3 joins: AI browsers (Comet, BrowserOS, Aside, Strawberry), privacy forks
  (LibreWolf, Mullvad, Waterfox), Ladybird and others, about 4.5 hours in all. Tor Browser is left
  out because it never loads 127.0.0.1. An app whose name isn't the browser's is found through its Homebrew cask.
- It commits the results to this file and `benchmarks/browsers.json` (`[skip ci]`), then
  starts the website's Pages workflow, which builds its page from this file.
- **Never on pull requests.** It holds macOS runners for about an hour and a half, and releases
  need them. To check a harness change, run it by hand with **quick** on (one iteration,
  10 tabs, about 40 minutes) when no release is building.
- A browser that doesn't install, needs a sign-in or doesn't report a score within the timeout gets
  "—" and a reason under the table. The rest still run.

**Limits of a cloud Mac.** Each browser runs on its own runner, all of the same kind. GitHub's macOS runners are virtual machines on Apple silicon with 3
cores and a virtual GPU. Scores are lower than on a real Mac, MotionMark most of all. Compare
browsers with each other on the same run, not with a score from your own Mac.

## Battery (by hand)

A virtual machine has no battery, so CI reports energy impact instead. Battery life needs a real
Mac laptop, once per release or so:

1. Charge to 100%, then unplug. Quit every other app. Set brightness to a fixed level (for example
   50%) and turn off auto-brightness, Low Power Mode and Wi-Fi changes.
2. For each browser, run
   `python3 scripts/browser-bench/bench.py battery --browser koru --minutes 60`. It opens a 1080p
   YouTube video (pass `--url` for another one) and logs the battery level every minute, then
   prints the percentage used an hour. Keep the video playing in a window of the same size.
3. Charge back to 100% between browsers, and alternate the order on a second pass.
4. Optionally, power in milliwatts: in another Terminal, `sudo powermetrics --samplers tasks
   --show-process-energy -i 60000 -n 10` while the video plays. CI can't do this: its Macs are
   virtual and have no power sensors.
5. Add a line under "Battery results" with the Mac, macOS, each browser's version and its % an hour.

### Battery results

None yet.
