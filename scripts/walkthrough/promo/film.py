#!/usr/bin/env python3
"""Cuts a short film of one feature from a walkthrough recording.

A promise on a title card, the feature in the real app with a camera that moves to what matters,
one line of caption at a time, and sound cued to the frame. Timing rules live in STYLE.md; what a
film shows lives in a beat sheet (films/<feature>.json).

Usage: film.py <clean.mp4> <chapters.json> <beats.json> <out.mp4> [--work folder] [--stills]
Input: the clean cut and chapters the Walkthrough video workflow puts on a release.
Needs ffmpeg, node with Playwright, numpy and Pillow. --stills writes a few frames and stops,
to check an edit before encoding it.
"""
import argparse
import json
import math
import os
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
FPS = 30
W, H = 1920, 1080
BOX_W, BOX_H, BOX_CY = 1440, 790, 505   # the window rests in this box, centered on BOX_CY
RADIUS = 20
TONE = "highpass=f=70:p=2,equalizer=f=3400:t=q:w=1.2:g=-3"
DISSOLVE = 0.22                         # between clips: short enough to read as a cut
# Where things sit on the window (center x, center y as fractions) and how close the camera goes.
FOCUS = {"window": (0.5, 0.5, 1.0), "page": (0.56, 0.5, 1.12), "commandBar": (0.5, 0.27, 2.1),
         "sidebar": (0.18, 0.32, 1.7), "address": (0.24, 0.12, 1.7), "sidebarFoot": (0.2, 0.8, 1.6)}


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args], check=True)


# Motion (STYLE.md). Apple's spring by duration and bounce, from 0 to 1.
def spring(t, duration=0.5, bounce=0.0):
    if t <= 0:
        return 0.0
    w, z = 2 * math.pi / duration, 1 - bounce
    if z >= 1:
        return 1 - math.exp(-w * t) * (1 + w * t)
    wd = w * math.sqrt(1 - z * z)
    return 1 - math.exp(-z * w * t) * (math.cos(wd * t) + (z * w / wd) * math.sin(wd * t))


def bezier(x1, y1, x2, y2):
    """A CSS cubic-bezier easing, solved for x by Newton steps."""
    def at(p1, p2, s):
        return 3 * p1 * s * (1 - s) ** 2 + 3 * p2 * s * s * (1 - s) + s ** 3

    def ease(x):
        x = min(1.0, max(0.0, x))
        s = x
        for _ in range(8):
            dx = (at(x1, x2, s + 1e-4) - at(x1, x2, s - 1e-4)) / 2e-4
            s = min(1.0, max(0.0, s - (at(x1, x2, s) - x) / (dx or 1e-6)))
        return at(y1, y2, s)
    return ease


CAMERA = bezier(0.65, 0.0, 0.25, 1.0)   # camera moves: slow out, long settle


def anchor(text, scene, clean, crop):
    """A time on the recording from a beat sheet: 'hero1-0.6', 'keys0.end+0.9', 't12.4', or
    'change(keys0.end+1)+0.3': the first frame after that where the window visibly changes
    (a page painting, a panel opening).

    Log times are shifted by the recording's lag (tour_lag()), so they point at the picture.
    """
    text = text.replace(" ", "")
    match = re.fullmatch(r"change\((.+)\)([+-][\d.]+)?", text)
    if match:
        return first_change(clean, crop, anchor(match.group(1), scene, clean, crop)) + float(match.group(2) or 0)
    match = re.fullmatch(r"t([\d.]+)", text)
    if match:
        return float(match.group(1))
    match = re.fullmatch(r"(hero|keys)(\d+)(?:\.(start|end))?([+-][\d.]+)?", text)
    if not match:
        sys.exit(f"Can't read the anchor {text!r}: use hero0, hero1-0.5, keys0.end+0.8, t12.4 or change(...)")
    kind, index, edge, shift = match.group(1), int(match.group(2)), match.group(3) or "start", float(match.group(4) or 0)
    if kind == "hero":
        return scene["heroes"][index]["time"] + scene["lag"] + shift
    begin, end = scene["keys"][index]
    return (end if edge == "end" else begin) + scene["lag"] + shift


def tour_lag(clean, crop, chapters):
    """How late the picture is behind the app's log, for the whole recording.

    The recorder starts a moment before its first frame is written, so log times are early by
    a second or two, the same all along. The first letter typed in the tour is the one moment
    both see sharply: it opens the list of suggestions under the bar.
    """
    if not chapters.get("keys"):
        return 0.0
    begin = chapters["keys"][0][0]
    change = window_changes(clean, crop, begin, 5, top_only=True)
    hits = np.nonzero((change > 0.3) & (change < 6))[0]
    return (hits[0] + 1) / FPS if len(hits) else 0.0


def window_changes(clean, crop, start, length, top_only=False):
    """How much the window changes from each frame to the next (mean of 0-255), small and gray."""
    x, y, w, h = crop[2], crop[3], crop[0], crop[1] // 2 if top_only else crop[1]
    sw, sh = w // 4 // 2 * 2, h // 4 // 2 * 2
    raw = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-ss", f"{max(0, start):.3f}", "-t", f"{length:.3f}",
                          "-i", clean, "-vf", f"fps={FPS},crop={w}:{h}:{x}:{y},scale={sw}:{sh},format=gray",
                          "-f", "rawvideo", "-"], check=True, capture_output=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, sh, sw).astype(np.int16)
    return np.abs(np.diff(frames, axis=0)).mean(axis=(1, 2))


def first_change(clean, crop, after, threshold=5.0):
    change = window_changes(clean, crop, after, 8)
    hits = np.nonzero(change > threshold)[0]
    if not len(hits):
        sys.exit(f"Nothing changes on screen in the 8 s after {after:.2f}")
    return after + (hits[0] + 1) / FPS


def scene_with_keys(chapters, title):
    scenes = chapters["scenes"]
    for i, scene in enumerate(scenes):
        if scene["title"] == title:
            end = scenes[i + 1]["time"] if i + 1 < len(scenes) else chapters["duration"]
            keys = [k for k in chapters.get("keys", []) if scene["time"] <= k[0] < end]
            return dict(scene, keys=keys, end=end)
    sys.exit(f"No scene called {title!r} in the chapters.")


class Clip:
    """Frames of the recording's window, read in order as the film asks for them."""

    def __init__(self, path, start, length, crop, speed=1.0):
        self.start, self.length, self.speed = start, length, speed
        self.w, self.h = crop[0], crop[1]
        self.process = subprocess.Popen(
            ["ffmpeg", "-hide_banner", "-loglevel", "error", "-ss", f"{start:.3f}", "-t", f"{length * speed + 0.5:.3f}", "-i", path,
             "-vf", f"fps={FPS},crop={crop[0]}:{crop[1]}:{crop[2]}:{crop[3]}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
            stdout=subprocess.PIPE)
        self.index, self.frame = -1, None

    def at(self, local):
        """The frame `local` seconds into the clip."""
        want = int(round(local * self.speed * FPS))
        while self.index < want:
            data = self.process.stdout.read(self.w * self.h * 3)
            if len(data) < self.w * self.h * 3:
                break
            self.frame = np.frombuffer(data, np.uint8).reshape(self.h, self.w, 3)
            self.index += 1
        return self.frame

    def close(self):
        self.process.kill()


def key_times(path, crop, begin, end):
    """When each key lands: frames where the text line of the command bar changes.

    The log only says when typing starts and stops; the clicks must match the letters on
    screen, so they come from the picture: only the bar's text line is read, so the page
    moving under the bar doesn't count, and two letters a frame apart make one click.
    """
    x0, x1, y0, y1 = 0.30, 0.70, 0.18, 0.30   # the bar's text line, as fractions of the window
    sub = [int(crop[0] * (x1 - x0)) // 2 * 2, int(crop[1] * (y1 - y0)) // 2 * 2,
           crop[2] + int(crop[0] * x0), crop[3] + int(crop[1] * y0)]
    raw = subprocess.run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-ss", f"{begin - 0.2:.3f}", "-t", f"{end - begin + 0.6:.3f}",
                          "-i", path, "-vf", f"fps={FPS},crop={sub[0]}:{sub[1]}:{sub[2]}:{sub[3]},format=gray",
                          "-f", "rawvideo", "-"], check=True, capture_output=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, sub[1], sub[0]).astype(np.int16)
    change = np.abs(np.diff(frames, axis=0)).mean(axis=(1, 2))
    times, last = [], -9
    for i, amount in enumerate(change):
        if 0.05 < amount < 8 and i - last >= 2:
            times.append(begin - 0.2 + (i + 1) / FPS)
            last = i
    return times


def window_mask(size, radius):
    scale = 3
    big = Image.new("L", (size[0] * scale, size[1] * scale), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size[0] * scale - 1, size[1] * scale - 1), radius * scale, fill=255)
    return big.resize(size, Image.LANCZOS)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("clean")
    parser.add_argument("chapters")
    parser.add_argument("beats")
    parser.add_argument("out")
    parser.add_argument("--work", default="film-work")
    parser.add_argument("--stills", action="store_true", help="write a few frames to check, don't encode")
    args = parser.parse_args()
    chapters = json.load(open(args.chapters, encoding="utf-8"))
    beats = json.load(open(args.beats, encoding="utf-8"))
    work = os.path.abspath(args.work)
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)

    probe = json.loads(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                                       "-of", "json", args.clean], check=True, capture_output=True, text=True).stdout)
    video_w, video_h = probe["streams"][0]["width"], probe["streams"][0]["height"]
    screen_w, _ = chapters.get("screen", [video_w, video_h])
    wx, wy, ww, wh = chapters.get("window", [0, 0, screen_w, video_h * screen_w // video_w])
    k = video_w / screen_w
    crop = [round(v * k) // 2 * 2 for v in (ww, wh, wx, wy)]
    fit = min(BOX_W / crop[0], BOX_H / crop[1])
    rest_w, rest_h = crop[0] * fit, crop[1] * fit
    rest_x, rest_y = (W - rest_w) / 2, BOX_CY - rest_h / 2

    delay = beats["lag"] if "lag" in beats else tour_lag(args.clean, crop, chapters)
    print(f"The picture is {delay:.2f} s behind the log")
    scenes = {}

    def scene_named(title):
        """A scene of the tour, with the recording's lag."""
        if title not in scenes:
            scene = scene_with_keys(chapters, title)
            scene["lag"] = delay
            scenes[title] = scene
        return scenes[title]

    # The film's timeline. Every number here is from STYLE.md.
    card = beats.get("card")
    t = 0.0
    timeline = {"pills": []}
    events = []
    if card:
        words = len(card["title"].split())
        press = [0.7 + 0.12 * i for i in range(len(card["keys"]))]
        title_at = press[-1] + 0.28
        # Reading: a fifth of a second per word plus a beat to take it in, never under 1.6 s.
        out = title_at + max(1.6, 0.22 * words + 1.0)
        timeline["card"] = {"start": 0.0, "keys": card["keys"], "title": card["title"], "press": press, "titleAt": title_at, "out": out}
        events += [{"at": p, "sound": "thock", "pitch": i * 2, "gain": 0.9, "pan": (i - (len(press) - 1) / 2) * 0.15}
                   for i, p in enumerate(press)]
        events.append({"at": title_at + 0.05, "sound": "chime", "pitch": -5, "gain": 0.22})
        t = out + 0.12
    enter_at = t

    clips = []
    for spec in beats["clips"]:
        scene = scene_named(spec.get("scene", beats["scene"]))
        start = anchor(spec["from"], scene, args.clean, crop)
        end = anchor(spec["to"], scene, args.clean, crop) if "to" in spec else start + spec["length"]
        speed = spec.get("speed", 1.0)
        # "hold": the last frame stays still this long, so the result is seen without the page moving on.
        hold = spec.get("hold", 0.0)
        length = (end - start) / speed + hold
        clips.append({"spec": spec, "scene": scene, "start": start, "length": length, "speed": speed, "at": t, "play": length - hold})
        t += length - DISSOLVE
    clips_end = t + DISSOLVE

    # Camera keys in film time: each clip names where to look and when, from its own start.
    # A key is [seconds into the clip, focus] or [seconds, focus, move length]; 0 is a cut.
    move = beats.get("cameraMove", 1.0)
    camera = [(enter_at, FOCUS["window"], move)]
    for clip in clips:
        for key in clip["spec"].get("camera", []):
            camera.append((clip["at"] + key[0], FOCUS[key[1]], key[2] if len(key) > 2 else move))
    leave_at = clips_end - 0.1
    camera.append((leave_at - 0.9, camera[-1][1], move))
    camera.append((leave_at, FOCUS["window"], move))

    def camera_at(time):
        """Where the camera is: each key starts a move toward it that takes `move` seconds."""
        cx, cy, z = camera[0][1]
        for at, (tx, ty, tz), length in camera[1:]:
            if time <= at:
                break
            p = CAMERA((time - at) / length) if length > 0 else 1.0
            cx, cy = cx + (tx - cx) * p, cy + (ty - cy) * p
            z = math.exp(math.log(z) + (math.log(tz) - math.log(z)) * p)  # zoom moves evenly to the eye
        return cx, cy, z

    # Captions and their sounds.
    for clip in clips:
        pill = clip["spec"].get("pill")
        if pill:
            at = clip["at"] + clip["spec"].get("pillAt", 0.5)
            words = len(pill.replace("*", "").split())
            until = clip["at"] + clip["length"] - DISSOLVE - 0.15
            if until - at < 0.22 * words + 1.0:
                print(f"warning: {pill!r} is up {until - at:.1f}s, short of its reading time: add hold to the clip")
            timeline["pills"].append({"text": pill, "in": at, "out": until})
            events.append({"at": at + 0.05, "sound": "pop", "gain": 0.35, "pitch": len(timeline["pills"]) * 2})
        for cue in clip["spec"].get("sounds", []):
            # Negative times count back from the clip's end.
            events.append(dict(cue, at=clip["at"] + (cue["at"] if cue["at"] >= 0 else clip["length"] + cue["at"])))
        if clip["spec"].get("keys") is not None and clip["spec"].get("enter", True):
            # Typing ends with Return, heard as the cut to what it did.
            events.append({"at": clip["at"] + clip["length"] - DISSOLVE / 2, "sound": "thock", "pitch": -3, "gain": 0.7})
        if clip["spec"].get("keys") is not None:
            scene, index = clip["scene"], clip["spec"]["keys"]
            begin, end = (v + scene["lag"] for v in scene["keys"][index])
            for i, when in enumerate(key_times(args.clean, crop, begin, end)):
                local = (when - clip["start"]) / clip["speed"]
                if 0 <= local <= clip["length"]:
                    events.append({"at": clip["at"] + local, "sound": "key", "pitch": float(np.random.default_rng(i).uniform(-1.5, 1.5)),
                                   "gain": 0.4 * float(np.random.default_rng(i + 99).uniform(0.85, 1.0)), "pan": 0.08})
    # The window arrives and leaves with a breath of air that peaks at its fastest moment.
    events.append({"at": enter_at - 0.15, "sound": "air", "length": 0.75, "gain": 0.5})
    events.append({"at": enter_at + 0.42, "sound": "tap", "gain": 0.35})
    for at, _, length in camera[1:-2]:
        if at > enter_at + 0.3 and length > 0:
            events.append({"at": at - 0.05, "sound": "air", "length": length, "gain": 0.22})
    outro_at = clips_end + 0.3   # after the window has gone: one thing at a time
    timeline["outro"] = {"at": outro_at + 0.15, "line": beats.get("outro", "A quiet browser for Mac.")}
    events.append({"at": outro_at, "sound": "air", "length": 1.2, "gain": 0.35})
    events.append({"at": outro_at + 0.2, "sound": "chime", "pitch": 0, "gain": 0.28})
    total = outro_at + beats.get("outroHold", 2.8)

    # Motion graphics: the background (quarter size, 15 fps) and the overlay, every frame.
    times = [i / FPS for i in range(int(total * FPS))]
    bg_times = [i / 15 for i in range(int(total * 15) + 1)]
    jobs = [{"kind": "background", "page": "film.html", "times": bg_times, "durations": [1 / 15] * len(bg_times), "out": f"{work}/bg", "scale": 0.25},
            {"kind": "overlay", "page": "film.html", "times": times, "durations": [1 / FPS] * len(times), "out": f"{work}/overlay",
             "alpha": True, "data": timeline}]
    if args.stills:
        picks = sorted({int(x * FPS) for x in beats.get("stills", [1.5, enter_at + 0.5, clips[0]["at"] + 1.5, outro_at + 1.5])})
        picks = [p for p in picks if p < len(times)]
        jobs[1]["times"] = [times[p] for p in picks]
        jobs[1]["durations"] = [1 / FPS] * len(picks)
    with open(f"{work}/jobs.json", "w", encoding="utf-8") as handle:
        json.dump(jobs, handle)
    subprocess.run(["node", os.path.join(HERE, "render.mjs"), f"{work}/jobs.json"], check=True)

    shadow_q = 4
    picks = None
    if args.stills:
        picks = {int(round(x * FPS)) for x in jobs[1]["times"]}
    encoder = None
    if not args.stills:
        encoder = subprocess.Popen(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24",
                                    "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-crf", "14", "-preset", "veryfast",
                                    "-pix_fmt", "yuv420p", f"{work}/picture.mp4"], stdin=subprocess.PIPE)
    readers = {}
    overlay_index = 0
    for n, time in enumerate(times):
        if picks is not None and n not in picks:
            continue
        cx, cy, z = camera_at(time)
        # The window's own motion: in on a spring, out with a small step back.
        enter = spring(time - enter_at, 0.75, 0.1)
        appear = min(1.0, max(0.0, spring(time - enter_at, 0.35, 0.0)))
        leave = min(1.0, max(0.0, (time - leave_at - 0.05) / 0.4)) ** 2
        own = (0.94 + 0.06 * enter) * (1 - 0.05 * leave)
        lift = 70 * (1 - enter) - 30 * leave
        alpha = appear * (1 - leave)

        # Stage to screen: zoom z about the focus point, which drifts toward the screen's center
        # as the camera gets closer (at z = 1 the stage is where it rests).
        fx, fy = rest_x + cx * rest_w, rest_y + cy * rest_h
        pull = min(1.0, max(0.0, (z - 1) / 0.4))
        ax, ay = fx + (W / 2 - fx) * pull, fy + (H / 2 - fy) * pull

        def to_screen(px, py):
            return ax + (px - fx) * z, ay + (py - fy) * z
        mid_x, mid_y = rest_x + rest_w / 2, rest_y + rest_h / 2
        sx0, sy0 = to_screen(mid_x - rest_w * own / 2, mid_y - rest_h * own / 2 + lift)
        sx1, sy1 = to_screen(mid_x + rest_w * own / 2, mid_y + rest_h * own / 2 + lift)

        # Background, drifting a little with the camera (parallax).
        bg = Image.open(f"{work}/bg/f{min(int(time * 15), len(bg_times) - 1):05d}.png").convert("RGB")
        pz = 1 + (z - 1) * 0.25
        bw, bh = bg.size
        cw, ch = bw / pz, bh / pz
        ox = (bw - cw) * (0.5 + (cx - 0.5) * 0.3)
        oy = (bh - ch) * (0.5 + (cy - 0.5) * 0.3)
        frame = bg.resize((W, H), Image.BILINEAR, box=(ox, oy, ox + cw, oy + ch))

        if alpha > 0.001 and clips:
            # Which recording frame: the clip playing now, and the next one during a dissolve.
            showing = []
            for i, clip in enumerate(clips):
                local = time - clip["at"]
                if -DISSOLVE <= local <= clip["length"] or (i == 0 and local < 0) or (i == len(clips) - 1 and local > 0):
                    local = min(max(local, 0), clip["play"])
                    if i not in readers:
                        readers[i] = Clip(args.clean, clip["start"], clip["length"], crop, clip["speed"])
                    weight = 1.0
                    if i > 0 and time - clip["at"] < 0:
                        continue
                    if i > 0 and time - clip["at"] < DISSOLVE:
                        weight = (time - clip["at"]) / DISSOLVE
                    showing.append((readers[i].at(local), weight))
            source = showing[0][0]
            for picture, weight in showing[1:]:
                if picture is not None and source is not None:
                    source = (source.astype(np.float32) * (1 - weight) + picture.astype(np.float32) * weight).astype(np.uint8)
            if source is not None:
                # The visible part of the window on screen, and where it comes from on the recording.
                vx0, vy0, vx1, vy1 = max(0, sx0), max(0, sy0), min(W, sx1), min(H, sy1)
                if vx1 - vx0 > 2 and vy1 - vy0 > 2:
                    kx, ky = crop[0] / (sx1 - sx0), crop[1] / (sy1 - sy0)
                    box = ((vx0 - sx0) * kx, (vy0 - sy0) * ky, (vx1 - sx0) * kx, (vy1 - sy0) * ky)
                    size = (int(round(vx1)) - int(round(vx0)), int(round(vy1)) - int(round(vy0)))
                    picture = Image.fromarray(source).resize(size, Image.BICUBIC, box=box)
                    # Soft shadow under the window, drawn small and blurred.
                    shade = Image.new("L", (W // shadow_q, H // shadow_q), 0)
                    ImageDraw.Draw(shade).rounded_rectangle(
                        (sx0 / shadow_q, (sy0 + 28 * z) / shadow_q, sx1 / shadow_q, (sy1 + 40 * z) / shadow_q), RADIUS * z / shadow_q,
                        fill=int(150 * alpha))
                    shade = shade.filter(ImageFilter.GaussianBlur(12)).resize((W, H), Image.BILINEAR)
                    frame.paste(Image.new("RGB", (W, H), (0, 0, 0)), (0, 0), shade)
                    # Rounded corners where the window's corners are on screen.
                    full = window_mask((max(1, int(round(sx1 - sx0))), max(1, int(round(sy1 - sy0)))), RADIUS * z) \
                        if (sx1 - sx0) * (sy1 - sy0) < 6e6 else None
                    if full is not None:
                        mask = full.crop((int(round(vx0 - sx0)), int(round(vy0 - sy0)),
                                          int(round(vx0 - sx0)) + size[0], int(round(vy0 - sy0)) + size[1]))
                    else:
                        mask = Image.new("L", size, 255)
                    if alpha < 0.999:
                        mask = mask.point(lambda v: int(v * alpha))
                    frame.paste(picture, (int(round(vx0)), int(round(vy0))), mask)

        over = Image.open(f"{work}/overlay/f{overlay_index:05d}.png")
        overlay_index += 1
        frame = frame.convert("RGBA")
        frame.alpha_composite(over)
        frame = frame.convert("RGB")
        if args.stills:
            frame.save(f"{work}/still-{time:05.2f}.jpg", quality=88)
        else:
            encoder.stdin.write(frame.tobytes())
    for reader in readers.values():
        reader.close()
    if args.stills:
        print(f"stills in {work}")
        return
    encoder.stdin.close()
    encoder.wait()

    cues = {"duration": total + 0.5, "beat_from": total + 10, "end": total - 1.2, "music": 0.55, "sub": 0.0, "music_highpass": 170, "duck": 3, "room": 1.1,
            "events": sorted(events, key=lambda e: e["at"])}
    with open(f"{work}/cues.json", "w", encoding="utf-8") as handle:
        json.dump(cues, handle, indent=1)
    subprocess.run([sys.executable, "-I", os.path.join(HERE, "audio.py"), f"{work}/cues.json", f"{work}/sound.wav"], check=True)
    # Clean the low rumble, take the edge off the harsh band, then loudness for the web: -14 LUFS, peaks under -1 dBTP, measured first so the gain is linear.
    measured = subprocess.run(["ffmpeg", "-hide_banner", "-i", f"{work}/sound.wav", "-af", f"{TONE},loudnorm=I=-14:TP=-1:LRA=11:print_format=json",
                               "-f", "null", "-"], capture_output=True, text=True).stderr
    stats = json.loads(measured[measured.rindex("{"):])
    norm = TONE + "," + (f"loudnorm=I=-14:TP=-1:LRA=11:measured_I={stats['input_i']}:measured_TP={stats['input_tp']}:"
            f"measured_LRA={stats['input_lra']}:measured_thresh={stats['input_thresh']}:offset={stats['target_offset']}:linear=true")
    ffmpeg("-i", f"{work}/picture.mp4", "-i", f"{work}/sound.wav", "-map", "0:v", "-map", "1:a", "-af", norm, "-ar", "48000",
           "-c:v", "libx264", "-crf", "18", "-preset", "slow", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k",
           "-movflags", "+faststart", "-shortest", args.out)
    print(f"{args.out}: {total:.1f}s, {len(clips)} clips, {len(events)} sounds")


if __name__ == "__main__":
    main()
