#!/usr/bin/env python3
"""Cuts the promo video for the blog from a walkthrough recording.

Input: the clean cut and the chapters the Walkthrough video workflow puts on a release
(Koru-N-walkthrough-clean.mp4, Koru-N-walkthrough-chapters.json). Output: a 1080p MP4 with an
intro, one shot per feature in a floating window with its title, transitions, an outro, and
music and sound effects made by audio.py.

Usage: promo.py <clean.mp4> <chapters.json> <build> <out.mp4> [--work folder]
Needs ffmpeg, node with Playwright, numpy and Pillow. Runs on Linux; ~5 minutes on 4 cores.
Which scenes go in, in what order and with what words: shots.json next to this file.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
FPS = 30
W, H = 1920, 1080
SHOT_Y, MAX_W, MAX_H = 250, 1500, 790   # the shot fits this box, centered
FADE = 0.6          # transition length
INTRO, OUTRO = 4.2, 5.0
RADIUS = 22
# Where each hero focus sits on the window (center x, center y, as fractions) and how far to zoom.
FOCUS = {"window": (0.5, 0.5, 1.04), "page": (0.58, 0.45, 1.18), "commandBar": (0.56, 0.24, 1.55),
         "sidebar": (0.2, 0.3, 1.6), "address": (0.24, 0.24, 1.5),
         "sidebarFoot": (0.22, 0.74, 1.5)}


def run(*args):
    subprocess.run(args, check=True)


def ffmpeg(*args):
    run("ffmpeg", "-hide_banner", "-loglevel", "error", "-y", *args)


def frames(start, end, fps=FPS):
    count = max(1, round((end - start) * fps))
    return [start + i / fps for i in range(count)]


def masks(work, width, height, left):
    """A rounded-corner alpha mask for the shot and a soft shadow under it, drawn once."""
    scale = 4
    big = Image.new("L", (width * scale, height * scale), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, width * scale - 1, height * scale - 1), RADIUS * scale, fill=255)
    big.resize((width, height), Image.LANCZOS).save(os.path.join(work, "mask.png"))
    # The shadow at quarter size: a wide blur costs little there and is scaled up after.
    q = 4
    shadow = Image.new("RGBA", (W // q, H // q), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (left // q, (SHOT_Y + 30) // q, (left + width) // q, (SHOT_Y + height + 40) // q), RADIUS // q, fill=(0, 0, 0, 170))
    shadow = shadow.filter(ImageFilter.GaussianBlur(14)).resize((W, H), Image.BILINEAR)
    # A hairline of light around the window, as glass has.
    edge = Image.new("RGBA", (W * 2, H * 2), (0, 0, 0, 0))
    ImageDraw.Draw(edge).rounded_rectangle(
        (left * 2 - 2, SHOT_Y * 2 - 2, (left + width) * 2 + 1, (SHOT_Y + height) * 2 + 1), RADIUS * 2 + 2,
        outline=(255, 255, 255, 46), width=2)
    shadow.alpha_composite(edge.resize((W, H), Image.LANCZOS))
    shadow.save(os.path.join(work, "shadow.png"))


def plan(chapters, shots):
    """Shots in the order of shots.json; scenes it doesn't name come after, unless skipped.

    A shot starts a moment before its scene's hero mark (the instant the app shows the feature)
    and zooms toward where it is; scenes without one start at a fixed offset, unzoomed.
    """
    scenes = {scene["title"]: (i, scene) for i, scene in enumerate(chapters["scenes"])}
    ends = [s["time"] for s in chapters["scenes"][1:]] + [chapters["duration"]]

    def shot_for(index, scene, shot):
        heroes = scene.get("heroes") or []
        pick = shot.get("hero", 0)
        if heroes and pick < len(heroes):
            hero = heroes[pick]
            start, focus = hero["time"] - shot.get("lead", shots.get("lead", 0.5)), hero["focus"]
        else:
            start, focus = scene["time"] + shot.get("offset", shots.get("offset", 1.2)), "window"
        length = min(shot.get("length", shots.get("length", 4.6)), ends[index] - start)
        if length < 2:
            return None
        return {"start": start, "length": length, "focus": shot.get("focus", focus),
                "title": shot.get("title", scene["title"]), "detail": shot.get("detail", scene["detail"])}

    chosen, named = [], set()
    for shot in shots["shots"]:
        named.add(shot["scene"])
        if not shot.get("skip") and shot["scene"] in scenes:
            chosen.append(shot_for(*scenes[shot["scene"]], shot))
    for title, (index, scene) in scenes.items():
        if title not in named:
            chosen.append(shot_for(index, scene, {}))
    return [c for c in chosen if c][: shots.get("max", 12)]


def zoom(focus, width, height):
    """A zoompan that eases from the whole window to the focus, then drifts in a little.

    The shot is scaled to twice its size first, so the moving crop lands on half pixels and
    doesn't shake.
    """
    cx, cy, target = FOCUS.get(focus, FOCUS["window"])
    p = "min(max((in/30-0.15)/1.3,0),1)"
    z = f"(1+({target}-1)*({p})*({p})*(3-2*({p}))+0.012*in/30)"
    # The same zoom as z, not zoompan's `zoom`, which lags a frame and pushes the view off the edge.
    x = f"max(0,min(iw-iw/{z},{cx}*iw-iw/{z}/2))"
    y = f"max(0,min(ih-ih/{z},{cy}*ih-ih/{z}/2))"
    return f"scale={width * 2}:{height * 2}:flags=lanczos,zoompan=z='{z}':x='{x}':y='{y}':d=1:s={width}x{height}:fps={FPS}"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("clean")
    parser.add_argument("chapters")
    parser.add_argument("build")
    parser.add_argument("out")
    parser.add_argument("--work", default="promo-work")
    parser.add_argument("--shots", default=os.path.join(HERE, "shots.json"), help="which scenes, in what order, with what words")
    args = parser.parse_args()
    chapters = json.load(open(args.chapters, encoding="utf-8"))
    shots = json.load(open(args.shots, encoding="utf-8"))
    work = os.path.abspath(args.work)
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)

    probe = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height:format=duration",
                            "-of", "json", args.clean], check=True, capture_output=True, text=True).stdout
    info = json.loads(probe)
    video_w, video_h = info["streams"][0]["width"], info["streams"][0]["height"]
    # The recording can be shorter than the log says (the app stopped early): shots stay inside it.
    chapters["duration"] = min(chapters["duration"], float(info["format"]["duration"]) - 0.1)
    screen_w, _ = chapters.get("screen", [video_w, video_h])
    x, y, w, h = chapters.get("window", [0, 0, screen_w, video_h * screen_w // video_w])
    k = video_w / screen_w
    crop = [round(v * k) // 2 * 2 for v in (w, h, x, y)]
    fit = min(MAX_W / crop[0], MAX_H / crop[1])
    shot_w, shot_h = round(crop[0] * fit / 2) * 2, round(crop[1] * fit / 2) * 2
    left = (W - shot_w) // 2
    masks(work, shot_w, shot_h, left)

    cut = plan(chapters, shots)
    if not cut:
        sys.exit("No shots: check shots.json against the chapters.")
    # Timeline: intro, shots, outro, each overlapping the next by FADE.
    pieces = [{"kind": "intro", "length": INTRO}] + [dict(s, kind="shot") for s in cut] + [{"kind": "outro", "length": OUTRO}]
    at = 0.0
    for piece in pieces:
        piece["at"] = at
        at += piece["length"] - FADE
    total = at + FADE

    # Motion graphics.
    jobs = [{"kind": "background", "times": frames(0, total, 15), "out": f"{work}/bg", "scale": 0.25}]
    jobs[0]["durations"] = [1 / 15] * len(jobs[0]["times"])
    intro_times = frames(0, INTRO)
    jobs.append({"kind": "brand", "data": {"line": "A quiet browser for Mac.", "small": f"Koru {args.build}", "out": INTRO - 0.7},
                 "times": intro_times, "durations": [1 / FPS] * len(intro_times), "out": f"{work}/intro", "alpha": True})
    outro_times = frames(0, OUTRO)
    jobs.append({"kind": "brand", "data": {"line": "Free and open source.", "small": "saissaken.github.io/koru"},
                 "times": outro_times, "durations": [1 / FPS] * len(outro_times), "out": f"{work}/outro", "alpha": True})
    for number, shot in enumerate(cut, 1):
        length = shot["length"]
        times = frames(0, 1.3) + [1.3] + frames(length - 0.5, length)
        durations = [1 / FPS] * len(frames(0, 1.3)) + [length - 0.5 - 1.3] + [1 / FPS] * len(frames(length - 0.5, length))
        jobs.append({"kind": "caption", "out": f"{work}/cap{number}", "alpha": True, "times": times, "durations": durations,
                     "data": {"eyebrow": f"{number:02d}", "title": shot["title"], "detail": shot["detail"], "length": length,
                              "left": left}})
    with open(f"{work}/jobs.json", "w", encoding="utf-8") as handle:
        json.dump(jobs, handle)
    run("node", os.path.join(HERE, "render.mjs"), f"{work}/jobs.json")

    ffmpeg("-f", "concat", "-safe", "0", "-i", f"{work}/bg/list.ffconcat", "-vf", f"scale={W}:{H}:flags=bicubic,fps={FPS},format=yuv420p",
           "-c:v", "libx264", "-crf", "12", "-preset", "veryfast", f"{work}/bg.mp4")

    # Each piece over the moving background, at its place in time.
    parts = []
    for i, piece in enumerate(pieces):
        part = f"{work}/part{i}.mp4"
        bg = ["-ss", f"{piece['at']:.3f}", "-t", f"{piece['length']:.3f}", "-i", f"{work}/bg.mp4"]
        if piece["kind"] == "shot":
            number = i
            ffmpeg(*bg, "-ss", f"{piece['start']:.3f}", "-t", f"{piece['length']:.3f}", "-i", args.clean,
                   "-loop", "1", "-t", f"{piece['length']:.3f}", "-i", f"{work}/mask.png",
                   "-loop", "1", "-t", f"{piece['length']:.3f}", "-i", f"{work}/shadow.png",
                   "-f", "concat", "-safe", "0", "-i", f"{work}/cap{number}/list.ffconcat",
                   "-filter_complex",
                   f"[1:v]fps={FPS},crop={crop[0]}:{crop[1]}:{crop[2]}:{crop[3]},{zoom(piece['focus'], shot_w, shot_h)},format=rgba[shot];"
                   f"[2:v]format=gray,scale={shot_w}:{shot_h}[mask];[shot][mask]alphamerge[rounded];"
                   f"[0:v][3:v]overlay=0:0:shortest=1[base];[base][rounded]overlay={left}:{SHOT_Y}:shortest=1[framed];"
                   f"[4:v]fps={FPS},format=rgba[cap];[framed][cap]overlay=0:0:eof_action=pass,format=yuv420p[v]",
                   "-map", "[v]", "-t", f"{piece['length']:.3f}", "-c:v", "libx264", "-crf", "14", "-preset", "veryfast", part)
        else:
            ffmpeg(*bg, "-f", "concat", "-safe", "0", "-i", f"{work}/{piece['kind']}/list.ffconcat",
                   "-filter_complex", f"[1:v]fps={FPS},format=rgba[g];[0:v][g]overlay=0:0:eof_action=repeat,format=yuv420p[v]",
                   "-map", "[v]", "-t", f"{piece['length']:.3f}", "-c:v", "libx264", "-crf", "14", "-preset", "veryfast", part)
        parts.append(part)

    # Join with crossfades.
    inputs, chain, last = [], [], "[0:v]"
    for part in parts:
        inputs += ["-i", part]
    for i in range(1, len(parts)):
        label = f"[x{i}]"
        chain.append(f"{last}[{i}:v]xfade=transition=fade:duration={FADE}:offset={pieces[i]['at']:.3f}{label}")
        last = label
    ffmpeg(*inputs, "-filter_complex", ";".join(chain), "-map", last, "-c:v", "libx264", "-crf", "14", "-preset", "veryfast",
           f"{work}/picture.mp4")

    # Sound, on the same cues.
    # Typing that falls inside a shot, moved to where the shot sits in the film.
    keys = []
    for piece in pieces:
        if piece["kind"] != "shot":
            continue
        for begin, end in chapters.get("keys", []):
            a, b = max(begin, piece["start"]), min(end, piece["start"] + piece["length"])
            if b > a:
                keys.append([round(piece["at"] + a - piece["start"], 3), round(piece["at"] + b - piece["start"], 3)])
    cues = {"duration": total, "bloom": [0.15, pieces[-1]["at"] + 0.1], "keys": keys,
            "whoosh": [p["at"] + FADE / 2 for p in pieces[1:]],
            "tick": [p["at"] + 0.25 for p in pieces if p["kind"] == "shot"],
            "beat_from": pieces[1]["at"], "end": pieces[-1]["at"] + 2.0}
    with open(f"{work}/cues.json", "w", encoding="utf-8") as handle:
        json.dump(cues, handle)
    run(sys.executable, "-I", os.path.join(HERE, "audio.py"), f"{work}/cues.json", f"{work}/sound.wav")

    ffmpeg("-i", f"{work}/picture.mp4", "-i", f"{work}/sound.wav", "-map", "0:v", "-map", "1:a",
           "-c:v", "libx264", "-crf", "18", "-preset", "slow", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k",
           "-movflags", "+faststart", "-shortest", args.out)
    poster = os.path.splitext(args.out)[0] + "-poster.jpg"
    ffmpeg("-ss", f"{pieces[1]['at'] + 2.0:.2f}", "-i", args.out, "-frames:v", "1", "-q:v", "2", poster)
    print(f"{args.out}: {total:.1f}s, {len(cut)} shots; poster {poster}")


if __name__ == "__main__":
    main()
