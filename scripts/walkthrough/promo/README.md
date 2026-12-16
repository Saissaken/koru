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
