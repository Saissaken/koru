# Promo cut

Turns a walkthrough recording into a short film for the blog: an intro with the mark, one shot per
feature in a floating window with an animated title, crossfades, an outro, and music and sound
effects synthesized by `audio.py` (no samples, nothing to license).

```sh
BUILD=59
curl -LO https://github.com/Saissaken/koru/releases/download/v$BUILD/Koru-$BUILD-walkthrough-clean.mp4
curl -LO https://github.com/Saissaken/koru/releases/download/v$BUILD/Koru-$BUILD-walkthrough-chapters.json
python3 scripts/walkthrough/promo/promo.py Koru-$BUILD-walkthrough-clean.mp4 Koru-$BUILD-walkthrough-chapters.json $BUILD koru-$BUILD.mp4
```

Needs ffmpeg, node with Playwright (`npm ci` in this folder installs the locked version), numpy and Pillow;
about 7 minutes on 4 cores.

- Each shot starts just before its scene's hero mark (`WALKTHROUGH-HERO`, the moment the app
  shows the feature) and eases in toward where it is on the window. Typing on screen
  (`WALKTHROUGH-KEYS`) gets soft key sounds.
- `shots.json`: which scenes go in, in what order, and the words on screen (`--shots` for another). Scenes it doesn't
  name are added at the end, so a new feature shows up without editing it.
- `graphics.html`: the motion graphics, drawn from a time `t` so every frame is exact.
- `render.mjs`: renders those frames with Playwright; held stills are one frame, not hundreds.
- `audio.py`: the music bed (84 BPM, four chords) and the bloom, whoosh and tick effects, cued
  from the edit.

Words on screen follow the site's tone: calm and plain, nothing we can't show in the shot.

## Short films, one feature each

`film.py` cuts a 10 to 20 second film of one feature from the same recording: a title card with
the promise, the feature in the real app with a camera that moves to what matters, one caption
at a time, and sound cued to the frame. The workflow makes one per beat sheet in `films/`.

```sh
python3 scripts/walkthrough/promo/film.py Koru-$BUILD-walkthrough-clean.mp4 Koru-$BUILD-walkthrough-chapters.json \
  scripts/walkthrough/promo/films/command-bar.json command-bar.mp4 [--stills]
```

- A beat sheet names the scene, the title card, and its clips. Clips start and end at anchors:
  `hero1-0.5`, `keys0.end+0.7`, `t12.4`, or `change(keys0.end+1)`, the first frame after that
  where the window visibly changes (a page painting). `hold` keeps the last frame still;
  `camera` is `[seconds, focus]` or `[seconds, focus, 0]` for a cut.
- The recorder starts before its first frame, so log times are a second or two early, the same
  all along: `film.py` measures that lag at the tour's first letter (the moment suggestions open
  under the bar). Key clicks come from the frames where the bar's text line changes, and each
  typing clip ends with Return's sound on the cut.
- A clip can take `"scene"` to come from another scene of the tour, so one film can tell a
  story across several (`films/command-bar-tour.json`).
- It warns when a caption is up for less than its reading time.
- `--stills` writes a few frames to check before the 2-minute encode.
- [STYLE.md](STYLE.md): the motion, pacing and sound rules, with their sources.
