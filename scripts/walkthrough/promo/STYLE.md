# How Koru's films move and sound

The rules `film.py`, `film.html` and `audio.py` follow, with the numbers behind them. A film is
easy to watch when the eye always knows where to look, nothing waits for nothing, and every
sound belongs to something on screen.

## Pacing

- **One promise per film.** One feature, one sentence on the title card, one caption at a time.
- **Reading time.** A line stays on screen 0.22 s per word plus 1 s to take it in, never under
  1.6 s (Netflix: 5/6 s to 7 s per subtitle; about 3 words a second).
- **Hold the result.** After an action, the result stays still 1 to 1.5 s before anything else
  moves; a busy result gets 2 to 3 s.
- **No dead time.** Loading is cut out: clips start when the page is ready, joined by a 0.22 s
  dissolve, short enough to read as a cut. Typing plays at real speed (about 12 keys a second).
- **One thing moves at a time.** The camera never moves while the result appears, and captions
  arrive after the camera has settled.

## Motion

- **One spring family**: Apple's spring by duration and bounce (WWDC23 "Animate with springs").
  Entrances 0.55 to 0.8 s with bounce 0.1 to 0.18; opacity never bounces and settles in 0.3 s,
  before the position does.
- **Nothing appears from nothing.** Elements arrive from 92 to 96% scale, 14 to 30 px lower and a
  6 px blur, and leave accelerating (ease-in), 0.3 s, a little up.
- **Stagger** words and keys by 60 ms.
- **Key presses** go down in 110 ms and come back on a bouncy spring (0.45 s, bounce 0.3).
- **Camera** (Screen Studio style): moves take 1 s on `cubic-bezier(0.65, 0, 0.25, 1)`, start
  about 0.3 s before the action, zoom 1.1 to 1.7x, and the zoom changes evenly to the eye
  (interpolated in log scale). The background drifts at a quarter of the camera (parallax).

## Sound

- **Every sound has a frame.** It lands on the frame of its impact or 10 ms before it (people
  accept sound up to 45 ms early, but only a few ms late). Key clicks come from the frames where
  letters appear, not from a guess.
- **Real instruments, not noise.** Every sound is a struck object: a few damped modes, each
  decaying at its own rate, plus a few ms of contact noise. Keys are a muted press and a
  quieter release 55 to 75 ms later; Return is a deeper wooden key; captions are a soft marimba
  note stepping up the scale; "done" is a rising C-E-G on an electric piano tine, in the
  music's key; moves are air that rises with the speed and pans across.
- **Soft attacks** (1 to 5 ms), short decays for clicks (20 to 60 ms), bells ring under 2 s.
- **Pleasant ranges.** Body between 150 Hz and 2 kHz; the harsh 2 to 5 kHz band is cut 3 dB on
  the master; rumble under 70 Hz is filtered.
- **Consonant intervals only.** A finished action is two bell notes a fifth apart, rising.
- **Variation.** Repeated sounds shift ±1.5 semitones and ±1 dB so they never sound like a
  machine gun.
- **Space.** A small warm room (1.1 s) with early reflections, whose highs die first; clicks
  almost centered, air and pads wide. The music bed loses its low end (under 170 Hz) so it
  never muddies the sounds on top, and a gentle 2:1 bus compressor glues it all.
- **Ducking.** The music steps back 3 dB under each sound (20 ms down, 450 ms back).
- **Loudness.** −14 LUFS integrated, peaks under −1 dBTP, measured then applied linearly.

## Sources

[WWDC23 Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/) ·
[WWDC18 Designing fluid interfaces](https://developer.apple.com/videos/play/wwdc2018/803/) ·
[Material motion tokens](https://github.com/material-components/material-components-android/blob/master/docs/theming/Motion.md) ·
[Netflix timed text](https://partnerhelp.netflixstudios.com/hc/en-us/articles/215758617-Timed-Text-Style-Guide-General-Requirements) ·
[Screen Studio zooms](https://screen.studio/guide/adding-editing-zooms) ·
[A/V sync thresholds](https://en.wikipedia.org/wiki/Audio-to-video_synchronization) ·
[Chowning, FM synthesis](https://web.eecs.umich.edu/~fessler/course/100/misc/chowning-73-tso.pdf)
