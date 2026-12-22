#!/usr/bin/env python3
"""Turns a walkthrough log into titles and chapters for the video.

The app prints `WALKTHROUGH-SCENE <unix time> | <title> | <detail>` as each scene starts and
`WALKTHROUGH-END <unix time>` at the end. Given the time the recording started, this writes:

- titles.ass: a lower-third title for each scene (burned in by ffmpeg's subtitles filter)
- chapters.txt: ffmpeg metadata, so players list the scenes as chapters
- chapters.json: the same scenes, their hero moments, the typing and where the window is on
  screen, for editing the video later
- trim.txt: where to cut the recording ("start duration", seconds)

Usage: titles.py walkthrough.log <recording start, unix time> <output folder>
"""
import json
import os
import sys

LEAD_IN = 1.5      # seconds of video kept before the first scene
TAIL = 2.0         # and after the last one
TITLE_TIME = 4.2   # how long each title stays up

HEADER = """[Script Info]
ScriptType: v4.00+
PlayResX: 1920
PlayResY: 1080
WrapStyle: 2

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Title,Helvetica Neue,54,&H00FFFFFF,&H00FFFFFF,&H50101010,&H64000000,1,0,0,0,100,100,0,0,3,18,0,2,80,80,120,1
Style: Detail,Helvetica Neue,32,&H00E6E6E6,&H00FFFFFF,&H50101010,&H64000000,0,0,0,0,100,100,0,0,3,14,0,2,80,80,64,1
Style: Step,Helvetica Neue,24,&H00BBBBBB,&H00FFFFFF,&H00000000,&H00000000,1,0,0,0,100,100,2,0,1,0,0,9,60,60,40,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""


def timestamp(seconds):
    seconds = max(0.0, seconds)
    hours, rest = divmod(seconds, 3600)
    minutes, secs = divmod(rest, 60)
    return f"{int(hours)}:{int(minutes):02d}:{secs:05.2f}"


def escape(text):
    return text.replace("\\", "\\\\").replace("{", "(").replace("}", ")").replace("\n", " ")


def parse(lines):
    scenes, end, screen, keys = [], None, {}, []
    for line in lines:
        line = line.strip()
        if line.startswith("WALKTHROUGH-SCREEN "):
            # WALKTHROUGH-SCREEN <width> <height> window <x> <top> <width> <height>, in points
            parts = line.split()
            if len(parts) == 8:
                screen = {"screen": [int(parts[1]), int(parts[2])], "window": [int(v) for v in parts[4:8]]}
        elif line.startswith("WALKTHROUGH-SCENE "):
            when, title, detail = (line[len("WALKTHROUGH-SCENE "):].split(" | ", 2) + ["", ""])[:3]
            scenes.append({"at": float(when), "title": title.strip(), "detail": detail.strip()})
        elif line.startswith("WALKTHROUGH-HERO ") and scenes:
            parts = line.split()
            scenes[-1].setdefault("heroes", []).append({"at": float(parts[1]), "focus": parts[2] if len(parts) > 2 else "window"})
        elif line.startswith("WALKTHROUGH-KEYS "):
            parts = line.split()
            keys.append([float(parts[1]), float(parts[2])])
        elif line.startswith("WALKTHROUGH-END "):
            end = float(line.split()[1])
    return scenes, end, screen, keys


def main():
    log, started, folder = sys.argv[1], float(sys.argv[2]), sys.argv[3]
    with open(log, encoding="utf-8", errors="replace") as handle:
        scenes, end, screen, keys = parse(handle)
    if not scenes:
        sys.exit("No WALKTHROUGH-SCENE lines in the log: the app didn't start the tour.")
    end = end or scenes[-1]["at"] + 10
    start = max(0.0, scenes[0]["at"] - started - LEAD_IN)
    duration = end - started + TAIL - start
    def at(moment):
        return round(moment - started - start, 2)

    for scene in scenes:
        scene["time"] = at(scene["at"])
        scene["heroes"] = [{"time": at(h["at"]), "focus": h["focus"]} for h in scene.get("heroes", [])]
    os.makedirs(folder, exist_ok=True)

    events = []
    for number, scene in enumerate(scenes, 1):
        begin, finish = scene["time"] + 0.3, scene["time"] + 0.3 + TITLE_TIME
        fade = r"{\fad(350,450)}"
        events.append(f"Dialogue: 1,{timestamp(begin)},{timestamp(finish)},Title,,0,0,0,,{fade}{escape(scene['title'])}")
        if scene["detail"]:
            events.append(f"Dialogue: 0,{timestamp(begin + 0.15)},{timestamp(finish)},Detail,,0,0,0,,{fade}{escape(scene['detail'])}")
        events.append(f"Dialogue: 0,{timestamp(begin)},{timestamp(finish)},Step,,0,0,0,,{fade}{number} / {len(scenes)}")
    with open(os.path.join(folder, "titles.ass"), "w", encoding="utf-8") as handle:
        handle.write(HEADER + "\n".join(events) + "\n")

    with open(os.path.join(folder, "chapters.txt"), "w", encoding="utf-8") as handle:
        handle.write(";FFMETADATA1\ntitle=Koru walkthrough\n")
        for index, scene in enumerate(scenes):
            stop = scenes[index + 1]["time"] if index + 1 < len(scenes) else duration
            title = scene["title"].replace("=", "\\=").replace(";", "\\;").replace("#", "\\#")
            handle.write(f"\n[CHAPTER]\nTIMEBASE=1/1000\nSTART={int(scene['time'] * 1000)}\nEND={int(stop * 1000)}\ntitle={title}\n")

    with open(os.path.join(folder, "chapters.json"), "w", encoding="utf-8") as handle:
        summary = dict(screen, duration=round(duration, 2), keys=[[at(a), at(b)] for a, b in keys],
                       scenes=[{k: s[k] for k in ("time", "title", "detail", "heroes")} for s in scenes])
        json.dump(summary, handle, indent=2, ensure_ascii=False)

    with open(os.path.join(folder, "trim.txt"), "w", encoding="utf-8") as handle:
        handle.write(f"{start:.2f} {duration:.2f}\n")
    print(f"{len(scenes)} scenes, cut {start:.1f}s + {duration:.1f}s")


if __name__ == "__main__":
    main()
