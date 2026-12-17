#!/usr/bin/env python3
"""Synthesizes the promo's sound: a calm music bed and the sound effects, from nothing but numpy.

Nothing is sampled or downloaded, so the sound has no license to track and every release can
make its own. Usage: audio.py cues.json out.wav

cues.json: {"duration": 62.0, "bloom": [0.4, 58.0], "whoosh": [4.1, 9.6], "tick": [4.6, 10.1],
            "beat_from": 4.0, "end": 58.0}
- bloom: a deep swell under the logo; whoosh: a transition; tick: a title appearing
- keys: [start, end] spans of typing on screen, filled with soft key clicks
- beat_from: the soft pulse starts here; end: the music resolves and fades out after this
- events: one-shot sounds cued to the frame they belong to (film.py), each
  {"at": 1.2, "sound": "thock" | "key" | "tap" | "pop" | "chime" | "air" | "bloom", "gain": 1,
   "pitch": 0 (semitones), "pan": 0 (-1 left .. 1 right), "length": 1.0 (air only)}
- duck: lower the music by this many dB under each event (3 is gentle), then let it back
Sound rules (STYLE.md): soft 1-5 ms attacks, energy kept out of the harsh 2-5 kHz band,
consonant intervals only, a little pitch and gain variation on repeats.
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


def mono(sound, pan=0.0):
    return np.stack([sound * (1 - pan) / 1.0, sound * (1 + pan) / 1.0], axis=1) * 0.5


def fm_bell(freq, length=1.2, ratio=2.0, index=2.5, decay=4.0):
    """A soft FM bell (Chowning): the brightness fades with the loudness, so it rings warm."""
    n = int(length * RATE)
    t = np.arange(n) / RATE
    env = np.exp(-t * decay) * envelope(n, 0.004, 0.08)
    modulator = index * env * np.sin(2 * np.pi * freq * ratio * t)
    return np.sin(2 * np.pi * freq * t + modulator) * env


def thock(pitch=0.0):
    """A key cap landing: a short pitched body under a muffled tap. Felt more than heard."""
    n = int(0.16 * RATE)
    t = np.arange(n) / RATE
    f = 150 * 2 ** (pitch / 12)
    sweep = f * (1 + 0.6 * np.exp(-t * 60))
    body = np.sin(2 * np.pi * np.cumsum(sweep) / RATE) * np.exp(-t * 32)
    tap = lowpass(RNG.standard_normal(n), 1800) * np.exp(-t * 260)
    return (body * 0.9 + tap * 0.5) * envelope(n, 0.0015, 0.02)


def soft_key(pitch=0.0):
    """One key of a quiet laptop keyboard: a damped click around 1-2 kHz with a little weight."""
    n = int(0.07 * RATE)
    t = np.arange(n) / RATE
    click = bandpass(RNG.standard_normal(n), 1500 * 2 ** (pitch / 12), 1.1) * np.exp(-t * 320)
    body = np.sin(2 * np.pi * 230 * 2 ** (pitch / 12) * t) * np.exp(-t * 110)
    return (click * 0.8 + body * 0.35) * envelope(n, 0.001, 0.01)


def pop(pitch=0.0):
    """A bubble: a sine gliding up a fifth in 90 ms, for something small appearing."""
    n = int(0.16 * RATE)
    t = np.arange(n) / RATE
    f = 520 * 2 ** (pitch / 12) * (1 + 0.5 * (1 - np.exp(-t * 40)))
    return np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.exp(-t * 26) * envelope(n, 0.003, 0.03)


def chime(pitch=0.0):
    """Something done: two bell notes a fifth apart, the upper one a beat later."""
    root = hz(72 + pitch)  # C5
    low = fm_bell(root, 1.5, ratio=2.0, index=1.8, decay=3.2)
    high = fm_bell(root * 1.5, 1.4, ratio=2.0, index=1.4, decay=3.6) * 0.75
    out = np.zeros(len(low) + int(0.07 * RATE))
    out[: len(low)] += low
    out[int(0.07 * RATE) : int(0.07 * RATE) + len(high)] += high
    return out * 0.5


def air(length=0.8):
    """A breath of air that follows a move: rises to the fastest moment, then settles."""
    return shaped_noise(length, [420, 1600, 700], 1.0, [0, 1, 0.15, 0]) * 1.4


def lowpass(signal, cutoff):
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1 / RATE)
    return np.fft.irfft(spectrum / np.sqrt(1 + (freqs / cutoff) ** 4), len(signal))


def bandpass(signal, center, width):
    spectrum = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(len(signal), 1 / RATE)
    gain = np.exp(-0.5 * (np.log2(np.maximum(freqs, 20) / center) / width) ** 2)
    return np.fft.irfft(spectrum * gain, len(signal)) * 3


SOUNDS = {"thock": thock, "key": soft_key, "pop": pop, "chime": chime, "tap": lambda pitch=0.0: thock(pitch + 7) * 0.6}


def event_sound(event):
    kind, pitch = event["sound"], event.get("pitch", 0.0)
    if kind == "air":
        sound = air(event.get("length", 0.8))
    elif kind == "bloom":
        return bloom() * event.get("gain", 1.0)
    else:
        sound = SOUNDS[kind](pitch)
    return mono(sound * event.get("gain", 1.0), max(-0.3, min(0.3, event.get("pan", 0.0))))


def music(duration, beat_from, end, sub_gain=0.32):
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
        sub = np.sin(2 * np.pi * hz(notes[0] - 12) * t) * envelope(len(t), 0.4, 1.0) * sub_gain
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
    mix = music(duration, cues.get("beat_from", 4.0), cues.get("end", duration - 3), cues.get("sub", 0.32)) * cues.get("music", 0.8)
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
    events = cues.get("events", [])
    for event in events:
        # Lead the picture by 10 ms: a sound a hair early reads as caused by the frame.
        add(effects, max(0.0, event["at"] - 0.01), event_sound(event))
    if events and cues.get("duck"):
        # Music steps back a few dB under each sound: 20 ms down, 450 ms back up.
        gain = np.ones(len(mix))
        floor = 10 ** (-cues["duck"] / 20)
        release = np.linspace(floor, 1, int(0.45 * RATE))
        for event in events:
            i = int(event["at"] * RATE)
            a = max(0, i - int(0.02 * RATE))
            gain[a:i] = np.minimum(gain[a:i], np.linspace(1, floor, i - a) if i > a else 1)
            hold = i + int(0.12 * RATE)
            gain[i:hold] = np.minimum(gain[i:hold], floor)
            end = min(len(gain), hold + len(release))
            gain[hold:end] = np.minimum(gain[hold:end], release[: end - hold])
        mix *= gain[:, None]
    mix += reverb(effects, seconds=cues.get("room", 1.6), mix=0.2)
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
