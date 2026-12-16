#!/usr/bin/env python3
"""Synthesizes the promo's sound: a calm music bed and the sound effects, from nothing but numpy.

Nothing is sampled or downloaded, so the sound has no license to track and every release can
make its own. Usage: audio.py cues.json out.wav

cues.json: {"duration": 62.0, "bloom": [0.4, 58.0], "whoosh": [4.1, 9.6], "tick": [4.6, 10.1],
            "beat_from": 4.0, "end": 58.0}
- bloom: a deep swell under the logo; whoosh: a transition; tick: a title appearing
- keys: [start, end] spans of typing on screen, filled with soft key clicks
- beat_from: the soft pulse starts here; end: the music resolves and fades out after this
"""
import json
import sys
import wave

import numpy as np

RATE = 48000
BPM = 84
BEAT = 60 / BPM
RNG = np.random.default_rng(7)

# Fmaj9, Am7(add11), Dm9, Bbmaj9(#11): two bars each. MIDI notes.
CHORDS = [
    [41, 53, 57, 60, 64, 67],
    [45, 52, 55, 60, 62, 64],
    [38, 50, 53, 57, 60, 64],
    [46, 53, 57, 60, 62, 64],
]


def hz(note):
    return 440.0 * 2 ** ((note - 69) / 12)


def envelope(n, attack, release):
    env = np.ones(n)
    a, r = min(n, int(attack * RATE)), min(n, int(release * RATE))
    if a:
        env[:a] = np.linspace(0, 1, a) ** 2
    if r:
        env[-r:] *= np.linspace(1, 0, r) ** 2
    return env


def add(track, start, sound):
    i = int(start * RATE)
    if i >= len(track):
        return
    sound = sound[: len(track) - i]
    track[i : i + len(sound)] += sound


def pad(duration, notes):
    """Soft additive pad: a few harmonics per note, slightly detuned left and right."""
    n = int(duration * RATE)
    t = np.arange(n) / RATE
    out = np.zeros((n, 2))
    for note in notes[1:]:
        for channel, detune in ((0, 0.9985), (1, 1.0015)):
            f = hz(note) * detune
            wobble = 1 + 0.0015 * np.sin(2 * np.pi * 0.23 * t + note)
            phase = 2 * np.pi * f * np.cumsum(wobble) / RATE
            voice = sum(np.sin(k * phase) / k**1.6 for k in (1, 2, 3, 4))
            out[:, channel] += voice
    return out * envelope(n, 1.6, 2.0)[:, None] / len(notes)


def pluck(note, length=1.4, pan=0.0):
    n = int(length * RATE)
    t = np.arange(n) / RATE
    f = hz(note)
    tone = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) * np.exp(-t * 9)) * np.exp(-t * 3.2)
    tone *= envelope(n, 0.008, 0.2)
    return np.stack([tone * (1 - pan) / 2, tone * (1 + pan) / 2], axis=1)


def kick():
    n = int(0.45 * RATE)
    t = np.arange(n) / RATE
    f = 44 + 70 * np.exp(-t * 28)
    body = np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-t * 7) * envelope(n, 0.006, 0.15)
    return np.repeat(body[:, None], 2, axis=1)


def shaped_noise(length, centers, width, gains):
    """Noise whose band moves: STFT frames of white noise kept around a center frequency."""
    n = int(length * RATE)
    size, hop = 2048, 512
    noise = RNG.standard_normal(n + size)
    out = np.zeros(n + size)
    window = np.hanning(size)
    freqs = np.fft.rfftfreq(size, 1 / RATE)
    frames = (n // hop) + 1
    for i in range(frames):
        k = i / max(1, frames - 1)
        center = np.interp(k, np.linspace(0, 1, len(centers)), centers)
        gain = np.interp(k, np.linspace(0, 1, len(gains)), gains)
        spectrum = np.fft.rfft(noise[i * hop : i * hop + size] * window)
        spectrum *= np.exp(-0.5 * (np.log2(np.maximum(freqs, 20) / center) / width) ** 2) * gain
        out[i * hop : i * hop + size] += np.fft.irfft(spectrum) * window
    return out[:n] / 12


def whoosh():
    left = shaped_noise(1.1, [300, 2600, 900], 0.9, [0, 1, 0])
    right = shaped_noise(1.1, [350, 2400, 800], 0.9, [0, 1, 0])
    return np.stack([left * 0.8, right], axis=1)


def tick():
    n = int(0.18 * RATE)
    t = np.arange(n) / RATE
    tone = np.sin(2 * np.pi * 2093 * t) * np.exp(-t * 45) + 0.5 * np.sin(2 * np.pi * 3136 * t) * np.exp(-t * 60)
    return np.repeat((tone * 0.25)[:, None], 2, axis=1)


def key_click():
    """A soft laptop key: a short noise burst with a low body, a little different each time."""
    n = int(0.06 * RATE)
    t = np.arange(n) / RATE
    body = np.sin(2 * np.pi * RNG.uniform(180, 240) * t) * np.exp(-t * 90)
    click = RNG.standard_normal(n) * np.exp(-t * 400)
    sound = (0.6 * body + 0.35 * click) * envelope(n, 0.0005, 0.01) * RNG.uniform(0.7, 1.0)
    pan = RNG.uniform(-0.25, 0.25)
    return np.stack([sound * (1 - pan), sound * (1 + pan)], axis=1) * 0.22


def bloom():
    n = int(3.2 * RATE)
    t = np.arange(n) / RATE
    swell = np.minimum(1, t / 0.9) ** 2 * np.exp(-np.maximum(0, t - 0.9) * 1.4)
    low = np.sin(2 * np.pi * 55 * t) + 0.5 * np.sin(2 * np.pi * 82.4 * t) + 0.25 * np.sin(2 * np.pi * 110 * t)
    air = shaped_noise(3.2, [500, 4000, 1500], 1.2, [0.2, 0.6, 0])
    body = (low * 0.5 + air) * swell
    return np.stack([body, body], axis=1)


def reverb(signal, seconds=2.8, mix=0.28):
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    out = np.zeros_like(signal)
    size = 1 << int(np.ceil(np.log2(len(signal) + n)))
    for channel in range(2):
        ir = RNG.standard_normal(n) * np.exp(-t * 6.9 / seconds)
        ir[: int(0.012 * RATE)] = 0  # a little pre-delay
        ir /= np.sqrt(np.sum(ir**2))
        wet = np.fft.irfft(np.fft.rfft(signal[:, channel], size) * np.fft.rfft(ir, size), size)[: len(signal)]
        out[:, channel] = signal[:, channel] * (1 - mix) + wet * mix * 2.2
    return out


def music(duration, beat_from, end):
    n = int(duration * RATE)
    bed = np.zeros((n, 2))
    bar = 4 * BEAT
    chord_time = 2 * bar
    count = int(np.ceil(end / chord_time)) + 1
    for i in range(count):
        start = i * chord_time
        notes = CHORDS[i % len(CHORDS)]
        add(bed, start, pad(chord_time + 2.0, notes) * 0.5)
        # Sub bass under the pad.
        length = chord_time + 0.5
        t = np.arange(int(length * RATE)) / RATE
        sub = np.sin(2 * np.pi * hz(notes[0] - 12) * t) * envelope(len(t), 0.4, 1.0) * 0.32
        add(bed, start, np.stack([sub, sub], axis=1))
        if start + 0.01 < beat_from or start > end:
            continue
        # Plucked arpeggio in eighths, up and down the chord an octave higher.
        pattern = [1, 3, 5, 2, 4, 5, 3, 2]
        for step in range(int(chord_time / (BEAT / 2))):
            note = notes[pattern[step % len(pattern)]] + 12
            add(bed, start + step * BEAT / 2, pluck(note, pan=0.5 if step % 2 else -0.5) * 0.16)
    # Soft pulse on 1 and 3, and a hush of air on the offbeats.
    beat = beat_from
    while beat < end - 0.1:
        add(bed, beat, kick() * 0.5)
        beat += 2 * BEAT
    bed = reverb(bed)
    # Fade out after the end, and a gentle fade in.
    fade = np.ones(n)
    fade[: int(1.5 * RATE)] = np.linspace(0, 1, int(1.5 * RATE)) ** 2
    tail = int(end * RATE)
    if tail < n:
        fade[tail:] = np.linspace(1, 0, n - tail) ** 1.5
    return bed * fade[:, None]


def main():
    cues = json.load(open(sys.argv[1], encoding="utf-8"))
    duration = cues["duration"]
    mix = music(duration, cues.get("beat_from", 4.0), cues.get("end", duration - 3)) * 0.8
    effects = np.zeros_like(mix)
    for at in cues.get("bloom", []):
        add(effects, at, bloom() * 0.9)
    for at in cues.get("whoosh", []):
        add(effects, at - 0.55, whoosh() * 0.55)
    for at in cues.get("tick", []):
        add(effects, at, tick())
    for begin, end in cues.get("keys", []):
        at = begin
        while at < end:
            add(effects, at, key_click())
            at += RNG.uniform(0.06, 0.12)
    mix += reverb(effects, seconds=1.6, mix=0.2)
    # Gentle limiter: soft clip, then normalize to -1 dBFS.
    mix = np.tanh(mix * 1.2)
    mix *= 0.89 / max(1e-6, np.max(np.abs(mix)))
    data = (mix * 32767).astype("<i2")
    with wave.open(sys.argv[2], "wb") as out:
        out.setnchannels(2)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(data.tobytes())
    print(f"{sys.argv[2]}: {duration:.1f}s")


if __name__ == "__main__":
    main()
