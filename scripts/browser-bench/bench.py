#!/usr/bin/env python3
"""Koru against other Mac browsers: Speedometer 3.1, JetStream 3, MotionMark 1.3, memory with 40
tabs and an energy proxy. See docs/BENCHMARKS.md.

    bench.py fetch  --suites DIR                  clone the three suites at their release branches
    bench.py run    --suites DIR --output FILE    run every browser, one after another (macOS)
    bench.py render FILE                          update docs/BENCHMARKS.md and benchmarks/browsers.json
    bench.py install --browsers a,b               install browsers with Homebrew
    bench.py list   --tier 1                      browser ids, as JSON, for the CI matrix
    bench.py merge  A.json B.json --output FILE   one report from per-browser reports
    bench.py serve  --suites DIR                  serve the suites to try one by hand
    bench.py battery --browser ID --minutes 60    log battery drain while a browser plays video

The suites are served unmodified from 127.0.0.1, so the network adds no noise and every browser
runs the same files. A small script (reporter.js) is added to each start page: it presses Start
where a suite needs it and posts the final score back here. Browsers are started with `open`,
the way a person starts them, with a fresh profile where the browser allows one. No WebDriver:
automation modes change how some browsers run.

Standard library only. Python 3.9 or later.
"""
import argparse
import datetime
import faulthandler
import http.server
import json
import os
import pathlib
import platform
import plistlib
import queue
import re
import shlex
import shutil
import signal
import statistics
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent

SUITES = {
    "speedometer": {
        "title": "Speedometer 3.1",
        "repo": "https://github.com/WebKit/Speedometer.git",
        "branch": "release/3.1",
        "root": "",
        "entry": "index.html?startAutomatically",
        "quick": "&iterationCount=1",
        "timeout": 10 * 60,
        "better": "higher",
    },
    "jetstream": {
        "title": "JetStream 3",
        "repo": "https://github.com/WebKit/JetStream.git",
        "branch": "JetStream3.0",
        "root": "",
        "entry": "index.html?startAutomatically=true",
        "quick": "&testIterationCount=2&testWorstCaseCount=1",
        "timeout": 15 * 60,
        "better": "higher",
        # JetStream's own server sends these; some workloads need SharedArrayBuffer.
        "headers": {"Cross-Origin-Opener-Policy": "same-origin", "Cross-Origin-Embedder-Policy": "require-corp"},
    },
    "motionmark": {
        "title": "MotionMark 1.3.1",
        "repo": "https://github.com/WebKit/MotionMark.git",
        "branch": "motionmark-release-1.3.1",
        "root": "MotionMark",
        "entry": "index.html",
        "quick": "",
        "timeout": 15 * 60,
        "better": "higher",
    },
}

CHROMIUM_ARGS = ["--user-data-dir={profile}", "--no-first-run", "--no-default-browser-check",
                 "--disable-search-engine-choice-screen"]

# Zen is Firefox: a fresh profile that skips the welcome screens. Nothing that changes speed.
GECKO_PREFS = """
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("datareporting.policy.dataSubmissionPolicyBypassNotification", true);
user_pref("zen.welcome-screen.seen", true);
user_pref("app.update.auto", false);
"""

def chromium(name, app, cask, tier=1):
    return {"name": name, "app": f"/Applications/{app}.app", "engine": "Blink", "args": CHROMIUM_ARGS, "cask": cask,
            "tier": tier}


def gecko(name, app, cask, tier=1):
    return {"name": name, "app": f"/Applications/{app}.app", "engine": "Gecko", "args": ["-profile", "{profile}"],
            "prefs": GECKO_PREFS, "cask": cask, "tier": tier}


def webkit(name, app, cask, tier=1, **extra):
    # Apps on the system WebKit: their pages run in com.apple.WebKit.* processes. Their data is
    # removed before each launch, so a relaunch never restores the last test's tab.
    return {"name": name, "app": f"/Applications/{app}.app", "engine": "WebKit", "webkit": True, "fresh": "container",
            "cask": cask, "tier": tier, **extra}


# Tier 1: the browsers reviews compare. See docs/BENCHMARKS.md.
BROWSERS = {
    "koru": webkit("Koru", "Koru", None),
    "safari": {"name": "Safari", "app": "/Applications/Safari.app", "engine": "WebKit", "webkit": True,
               "extra": r"Safari", "tier": 1},
    "chrome": chromium("Chrome", "Google Chrome", "google-chrome"),
    "firefox": gecko("Firefox", "Firefox", "firefox"),
    "edge": chromium("Edge", "Microsoft Edge", "microsoft-edge"),
    "brave": chromium("Brave", "Brave Browser", "brave-browser"),
    "arc": chromium("Arc", "Arc", "arc"),
    "dia": chromium("Dia", "Dia", "thebrowsercompany-dia"),
    "zen": gecko("Zen", "Zen", "zen"),
    "helium": chromium("Helium", "Helium", "helium-browser"),
    "orion": webkit("Orion", "Orion", "orion", data=["Library/Application Support/Orion"]),
    "vivaldi": chromium("Vivaldi", "Vivaldi", "vivaldi"),
    "opera": chromium("Opera", "Opera", "opera"),
    "duckduckgo": webkit("DuckDuckGo", "DuckDuckGo", "duckduckgo"),
    # Not a browser people use: one WKWebView in a window (plain-webview/), the floor for any app
    # on the system WebKit. Only for comparisons (speed-bisect.yml); never published.
    "plain": webkit("Plain WKWebView", "PlainWebView", None, tier=9, build="plain-webview/build.sh"),
    # Tier 2: small Mac browsers, most of them Arc replacements. App names come from the cask
    # when they differ from the browser's name.
    "search": webkit("Search", "Search", "search-browser", tier=2),
    "crest": chromium("Crest", "Crest", "crest-browser", tier=2),
    "nook": webkit("Nook", "Nook", "nook", tier=2),
    "cra": chromium("Cra", "Cra", "cra", tier=2),
    "ardia": chromium("Ardia", "Ardia", "ardia-browser/tap/ardia", tier=2),
    "zigzag": webkit("Zigzag", "Zigzag", "zigaowang/tap/zigzag", tier=2),
    "yab": webkit("YAB", "YAB", "yetanotherbrowser/tap/yab", tier=2),
    "phi": chromium("Phi", "Phi", "phibrowser/tap/phi", tier=2),
    "meridian": chromium("Meridian", "Meridian", "undermove/tap/meridian", tier=2),
    # Tier 3: AI browsers, privacy forks and the rest. Monthly, they add two hours.
    # Not here: Tor Browser (it never loads 127.0.0.1) and Brave Origin (paid on Mac).
    "comet": chromium("Comet", "Comet", "comet", tier=3),
    "browseros": chromium("BrowserOS", "BrowserOS", "browseros", tier=3),
    "aside": chromium("Aside", "Aside", "aside", tier=3),
    "strawberry": chromium("Strawberry", "Strawberry", "strawberry", tier=3),
    "opera-gx": chromium("Opera GX", "Opera GX", "opera-gx", tier=3),
    "opera-air": chromium("Opera Air", "Opera Air", "opera-air", tier=3),
    "waterfox": gecko("Waterfox", "Waterfox", "waterfox", tier=3),
    "librewolf": gecko("LibreWolf", "LibreWolf", "librewolf", tier=3),
    "mullvad": gecko("Mullvad Browser", "Mullvad Browser", "mullvad-browser", tier=3),
    "pale-moon": gecko("Pale Moon", "Pale Moon", "pale-moon", tier=3),
    "glide": gecko("Glide", "Glide", "glide-browser", tier=3),
    "ladybird": {"name": "Ladybird", "app": "/Applications/Ladybird.app", "engine": "LibWeb", "cask": "ladybird",
                 "tier": 3},
    "ungoogled-chromium": chromium("Ungoogled Chromium", "Chromium", "ungoogled-chromium", tier=3),
    "wavebox": chromium("Wavebox", "Wavebox", "wavebox", tier=3),
    "polypane": chromium("Polypane", "Polypane", "polypane", tier=3),
    "yandex": chromium("Yandex", "Yandex", "yandex", tier=3),
    "whale": chromium("Whale", "Whale", "naver-whale", tier=3),
    "ulaa": chromium("Ulaa", "Ulaa", "ulaa", tier=3),
}

TABS = 40
SETTLE_SECONDS = 60        # after the last tab opens, before memory is read
ENERGY_SECONDS = 120       # idle with every tab open, for the energy proxy
TAB_GAP_SECONDS = 2
OPEN_TIMEOUT = 60           # `open` normally returns in a second
STUCK_SECONDS = 20 * 60    # print every thread's stack if the run makes no progress for this long


def say(message):
    print(message, flush=True)
    # Each line is progress: if none comes for a long time, the log shows where the run is stuck.
    faulthandler.dump_traceback_later(STUCK_SECONDS, repeat=True)


# MARK: Serving the suites

class Server:
    """Serves the suites, adds reporter.js to each start page and collects the posted results."""

    def __init__(self, suites_dir):
        self.suites_dir = pathlib.Path(suites_dir)
        self.results = queue.Queue()
        self.requests = {}      # suite → requests served, to tell "never loaded" from "stalled"
        self.progress = {}      # suite → the reporter's last heartbeat
        reporter = (HERE / "reporter.js").read_bytes()
        server = self

        class Handler(http.server.SimpleHTTPRequestHandler):
            extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
                              ".js": "text/javascript", ".mjs": "text/javascript", ".wasm": "application/wasm",
                              ".json": "application/json", ".svg": "image/svg+xml"}

            def log_message(self, *args):
                pass

            def handle(self):
                try:
                    super().handle()
                except (BrokenPipeError, ConnectionResetError):
                    pass   # the browser closed the page mid-download; nothing to do

            def suite(self):
                name = self.path.lstrip("/").split("/", 1)[0]
                return name if name in SUITES else None

            def translate_path(self, path):
                name = self.suite()
                if not name:
                    return str(server.suites_dir / "missing")
                rest = urllib.parse.unquote(path.split("?", 1)[0].split("#", 1)[0]).lstrip("/").split("/", 1)
                relative = rest[1] if len(rest) > 1 else ""
                base = (server.suites_dir / name / SUITES[name]["root"]).resolve()
                target = (base / relative).resolve()
                if base != target and base not in target.parents:
                    return str(base / "missing")
                return str(target)

            def end_headers(self):
                name = self.suite()
                for key, value in (SUITES[name].get("headers", {}) if name else {}).items():
                    self.send_header(key, value)
                self.send_header("Cache-Control", "no-store")
                super().end_headers()

            def do_GET(self):
                path = self.path.split("?", 1)[0]
                if self.suite():
                    server.requests[self.suite()] = server.requests.get(self.suite(), 0) + 1
                if path == "/__koru-bench/reporter.js":
                    return self.reply(200, "text/javascript", reporter)
                if path == "/__koru-bench/hello.html":
                    server.requests["launch"] = server.requests.get("launch", 0) + 1
                    return self.reply(200, "text/html; charset=utf-8", HELLO)
                name = self.suite()
                if name and path.rstrip("/") in (f"/{name}", f"/{name}/index.html"):
                    page = pathlib.Path(self.translate_path(f"/{name}/index.html")).read_text(encoding="utf-8")
                    tag = f'<script src="/__koru-bench/reporter.js" data-suite="{name}"></script>'
                    page = page.replace("</body>", tag + "</body>", 1) if "</body>" in page else page + tag
                    return self.reply(200, "text/html; charset=utf-8", page.encode())
                return super().do_GET()

            def do_POST(self):
                if self.path != "/__koru-bench/result":
                    return self.reply(404, "text/plain", b"")
                body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
                try:
                    message = json.loads(body)
                except ValueError:
                    message = {}
                message["received"] = time.monotonic()
                if "progress" in message:
                    server.progress[message.get("suite")] = message["progress"]
                elif message:
                    server.results.put(message)
                return self.reply(204, "text/plain", b"")

            def reply(self, code, kind, data):
                self.send_response(code)
                self.send_header("Content-Type", kind)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                if data:
                    self.wfile.write(data)

        self.httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.port = self.httpd.server_address[1]
        threading.Thread(target=self.httpd.serve_forever, daemon=True).start()

    def url(self, suite, quick=False):
        spec = SUITES[suite]
        return f"http://127.0.0.1:{self.port}/{suite}/{spec['entry']}{spec['quick'] if quick else ''}"

    def wait(self, suite, timeout, nudge=None):
        """The suite's result, or an error after timeout. If the page hasn't been asked for after
        3 minutes, nudge() runs once (it hands the address to the browser again)."""
        start = time.monotonic()
        deadline = start + timeout
        while time.monotonic() < deadline:
            if nudge and time.monotonic() - start > 180 and not self.requests.get(suite):
                say("  the page wasn't requested after 3 minutes; opening it again")
                nudge()
                nudge = None
            try:
                result = self.results.get(timeout=5)
            except queue.Empty:
                continue
            if result.get("suite") == suite:
                return result
        if not self.requests.get(suite):
            return {"error": f"the page never loaded ({timeout // 60} minutes)"}
        last = self.progress.get(suite)
        return {"error": f"no result after {timeout // 60} minutes" + (f"; last seen: {last}" if last else "; the page loaded, the script never reported")}

    def hello(self, run):
        return f"http://127.0.0.1:{self.port}/__koru-bench/hello.html?run={run}"

    def drain(self):
        self.requests.clear()
        self.progress.clear()
        while not self.results.empty():
            self.results.get_nowait()

    def stop(self):
        self.httpd.shutdown()


# The launch test's page: as small as a page gets. It reports once it has loaded.
HELLO = (b'<!DOCTYPE html><title>Hello</title><h1>Hello</h1><script>addEventListener("load", () => '
         b'fetch("/__koru-bench/result", {method: "POST", body: JSON.stringify({suite: "launch"})}))</script>')


# MARK: Browsers

def processes():
    """pid → executable path, for every process."""
    out = subprocess.run(["ps", "-axo", "pid=,comm="], capture_output=True, text=True).stdout
    table = {}
    for line in out.splitlines():
        pid, _, command = line.strip().partition(" ")
        if pid.isdigit():
            table[int(pid)] = command.strip()
    return table


class Browser:
    def __init__(self, browser_id, app=None, extra_args=()):
        self.id = browser_id
        self.extra_args = list(extra_args)
        self.spec = BROWSERS[browser_id]
        self.app = app or self.spec["app"]
        if not pathlib.Path(self.app).exists() and self.spec.get("cask"):
            self.app = cask_app(self.spec["cask"]) or self.app
        self.before = set()
        self.profile = None

    @property
    def name(self):
        return self.spec["name"]

    def info(self):
        plist_path = pathlib.Path(self.app) / "Contents/Info.plist"
        try:
            with plist_path.open("rb") as f:
                plist = plistlib.load(f)
        except OSError:
            return {}
        return {"version": plist.get("CFBundleShortVersionString", ""), "build": plist.get("CFBundleVersion", ""),
                "bundleId": plist.get("CFBundleIdentifier", ""), "executable": plist.get("CFBundleExecutable", "")}

    def installed(self):
        return pathlib.Path(self.app).exists()

    @property
    def bundle(self):
        # Matched by bundle name: /Applications/Safari.app runs from a cryptex under another path.
        return "/" + pathlib.Path(self.app).name + "/"

    def is_main(self, command):
        return self.bundle + "Contents/MacOS/" in command

    def owns(self, command):
        if self.bundle in command:
            return True
        if self.spec.get("webkit") and "com.apple.WebKit." in command:
            return True
        extra = self.spec.get("extra")
        return bool(extra and re.search(extra, command))

    def pids(self):
        """Processes started since launch that belong to this browser, its helpers and its WebKit processes."""
        return [pid for pid, command in processes().items() if pid not in self.before and self.owns(command)]

    def fresh_state(self):
        if self.spec.get("fresh") == "container":
            # Empty the app's data, but keep its sandbox container: macOS won't start a sandboxed
            # app again in the same session once its container folder is gone.
            bundle = self.info().get("bundleId")
            if bundle:
                library = pathlib.Path.home() / "Library/Containers" / bundle / "Data/Library"
                for folder in ("Application Support", "WebKit", "Caches", "Cookies", "HTTPStorages",
                               "Saved Application State"):
                    shutil.rmtree(library / folder, ignore_errors=True)
                shutil.rmtree(pathlib.Path.home() / "Library/Application Support" / bundle, ignore_errors=True)
            for folder in self.spec.get("data", []):
                shutil.rmtree(pathlib.Path.home() / folder, ignore_errors=True)
        self.profile = tempfile.mkdtemp(prefix=f"koru-bench-{self.id}-")
        if self.spec.get("prefs"):
            pathlib.Path(self.profile, "user.js").write_text(self.spec["prefs"])

    def launch(self, url, fresh=True):
        """Starts the browser on url. fresh=False keeps the profile of the last launch (a warm start)."""
        self.quit(keep=not fresh)
        if fresh or not self.profile:
            self.fresh_state()
        self.before = set(processes())
        args = [a.format(profile=self.profile) for a in self.spec.get("args", [])]
        if args:
            # Browsers that take a profile on the command line start from their own executable:
            # `open -n -a … --args` could wait forever on the CI Mac and never return.
            self.start_executable([*args, url])
            return
        # Ignore saved windows, so a relaunch never reopens the last run's page.
        persistence = ["-ApplePersistenceIgnoreState", "YES", *self.extra_args]
        try:
            subprocess.run(["open", "-a", self.app, url, "--args", *persistence], check=True, timeout=OPEN_TIMEOUT)
        except subprocess.TimeoutExpired:
            # Some apps never answer `open` on the CI Mac; started directly they do.
            say(f"  `open` didn't return in {OPEN_TIMEOUT} s; starting the executable")
            self.quit(keep=True)
            self.start_executable([*persistence, url])

    def start_executable(self, args):
        executable = pathlib.Path(self.app) / "Contents/MacOS" / self.info().get("executable", "")
        subprocess.Popen([str(executable), *args], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)

    def open(self, url):
        """Opens another tab in the running browser, the way clicking a link in another app does."""
        try:
            subprocess.run(["open", "-a", self.app, url], check=False, timeout=OPEN_TIMEOUT)
        except subprocess.TimeoutExpired:
            say(f"  `open` didn't return in {OPEN_TIMEOUT} s")

    def settle(self, limit=120, quiet=0.5, window=5):
        """Waits until the browser's processes use less than `quiet` CPU seconds in `window`
        seconds: first-launch work (Koru downloads and compiles its blocking lists) is over."""
        deadline = time.monotonic() + limit
        while time.monotonic() < deadline:
            pids = self.pids()
            start = cpu_seconds(pids)
            time.sleep(window)
            if pids and cpu_seconds(pids) - start < quiet:
                return True
        return False

    def quit(self, keep=False):
        main = [pid for pid, command in processes().items() if self.is_main(command)]
        for sig in (signal.SIGTERM, signal.SIGKILL):
            for pid in main:
                try:
                    os.kill(pid, sig)
                except ProcessLookupError:
                    pass
            for _ in range(20):
                if not any(self.is_main(command) for command in processes().values()):
                    break
                time.sleep(0.5)
        if self.profile and not keep:
            shutil.rmtree(self.profile, ignore_errors=True)
            self.profile = None
        time.sleep(2)


# MARK: Memory and energy

def parse_megabytes(text):
    match = re.match(r"([\d.]+)([BKMGT])", text)
    if not match:
        return 0.0
    scale = {"B": 1 / 1048576, "K": 1 / 1024, "M": 1, "G": 1024, "T": 1048576}[match.group(2)]
    return float(match.group(1)) * scale


def top_samples(pids, samples, interval):
    """Per sample: (memory in MB, energy impact) summed over pids, from `top`, which reports the
    same footprint and energy impact as Activity Monitor."""
    if not pids:
        return []
    command = ["top", "-l", str(samples), "-s", str(interval), "-stats", "pid,mem,power"]
    out = subprocess.run(command, capture_output=True, text=True).stdout
    wanted = set(pids)
    blocks, current = [], None
    for line in out.splitlines():
        fields = line.split()
        if fields[:1] == ["PID"]:
            current = [0.0, 0.0]
            blocks.append(current)
        elif current is not None and len(fields) >= 3 and fields[0].isdigit() and int(fields[0]) in wanted:
            current[0] += parse_megabytes(fields[1])
            try:
                current[1] += float(fields[2])
            except ValueError:
                pass
    return blocks


def cpu_seconds(pids):
    if not pids:
        return 0.0
    out = subprocess.run(["ps", "-o", "time=", "-p", ",".join(map(str, pids))], capture_output=True, text=True).stdout
    total = 0.0
    for value in out.split():
        parts = [float(p) for p in value.split(":")]
        while len(parts) < 3:
            parts.insert(0, 0.0)
        total += parts[0] * 3600 + parts[1] * 60 + parts[2]
    return total


def measure_tabs(browser, urls, settle, energy):
    browser.launch(urls[0])
    time.sleep(5)
    for url in urls[1:]:
        browser.open(url)
        time.sleep(TAB_GAP_SECONDS)
    time.sleep(settle)
    pids = browser.pids()
    memory = [block[0] for block in top_samples(pids, 3, 5)]
    start_cpu = cpu_seconds(pids)
    samples = top_samples(pids, max(2, energy // 10 + 1), 10)[1:]   # the first sample has no energy yet
    cpu = cpu_seconds(browser.pids()) - start_cpu
    browser.quit()
    if not memory:
        return {"error": "no processes found"}, {"error": "no processes found"}
    total = statistics.median(memory)
    return ({"tabs": len(urls), "totalMB": round(total), "perTabMB": round(total / len(urls), 1),
             "processes": len(pids)},
            {"seconds": energy, "energyImpact": round(statistics.mean(s[1] for s in samples), 1) if samples else None,
             "cpuSeconds": round(cpu, 1)})


def measure_launch(browser, server, runs):
    """Time from `open` to a small local page loaded: once with a new profile (cold), then
    `runs` times with the same profile, as people start a browser every day (warm)."""
    times = []
    for run in range(runs + 1):
        server.drain()
        start = time.monotonic()
        browser.launch(server.hello(run), fresh=run == 0)
        result = server.wait("launch", 120)
        if "error" in result:
            browser.quit()
            return {"error": result["error"]}
        times.append(result["received"] - start)
    browser.quit()
    return {"coldMs": round(times[0] * 1000), "warmMs": round(statistics.median(times[1:]) * 1000), "runs": runs}


# MARK: Commands

def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True, check=True).stdout.strip()


def fetch(args):
    suites = pathlib.Path(args.suites)
    suites.mkdir(parents=True, exist_ok=True)
    for name, spec in SUITES.items():
        target = suites / name
        if not target.exists():
            say(f"Cloning {spec['title']} ({spec['branch']})")
            git("clone", "--depth", "1", "--branch", spec["branch"], spec["repo"], str(target))
        package = target / "package.json"
        if package.exists() and '"decompress"' in package.read_text():
            # JetStream ships some files compressed; its own test runner expands them first.
            subprocess.run(["npm", "install", "--no-audit", "--no-fund"], cwd=target, check=False)
            subprocess.run(["npm", "run", "decompress"], cwd=target, check=False)


def cask_app(cask):
    """Where an installed cask put its app, from Homebrew, for apps not named like the browser."""
    out = subprocess.run(["brew", "info", "--cask", "--json=v2", cask], capture_output=True, text=True).stdout
    try:
        for artifact in json.loads(out)["casks"][0].get("artifacts", []):
            for entry in artifact.get("app", []):
                if isinstance(entry, str):
                    return f"/Applications/{entry}"
    except (ValueError, KeyError, IndexError):
        pass
    return None


def install(args):
    """Installs the chosen browsers with Homebrew. One that fails is reported and skipped."""
    for browser_id in args.browsers.split(","):
        spec = BROWSERS[browser_id]
        if spec.get("build") and not Browser(browser_id).installed():
            say(f"Building {spec['name']}")
            if subprocess.run([str(HERE / spec["build"])]).returncode != 0:
                say(f"::warning::{spec['name']} didn't build")
            continue
        if not spec.get("cask") or Browser(browser_id).installed():
            continue
        say(f"Installing {spec['name']} ({spec['cask']})")
        if subprocess.run(["brew", "install", "--cask", spec["cask"]]).returncode != 0:
            say(f"::warning::{spec['name']} didn't install")
            continue
        # A downloaded app asks "are you sure you want to open it?" on first launch, and on the
        # CI Mac nobody answers: `open` then never returns. Homebrew no longer skips that itself.
        app = Browser(browser_id).app
        subprocess.run(["xattr", "-dr", "com.apple.quarantine", app], check=False)


def list_browsers(args):
    """The browser ids of a tier and below, as JSON, for the workflow's job matrix."""
    print(json.dumps([b for b, spec in BROWSERS.items() if spec["tier"] <= args.tier]))


def merge(args):
    """One report from the per-browser reports of a run, in the order of BROWSERS."""
    reports = [json.loads(pathlib.Path(f).read_text()) for f in args.reports]
    if not reports:
        sys.exit("No reports.")
    merged = dict(reports[0])
    browsers = [b for r in reports for b in r["browsers"]]
    order = list(BROWSERS)
    merged["browsers"] = sorted(browsers, key=lambda b: order.index(b["id"]) if b["id"] in order else len(order))
    merged["date"] = min(r["date"] for r in reports)
    write(merged, args.output)


def machine():
    def sysctl(key):
        return subprocess.run(["sysctl", "-n", key], capture_output=True, text=True).stdout.strip()

    info = {"os": platform.platform()}
    if sys.platform == "darwin":
        version = subprocess.run(["sw_vers", "-productVersion"], capture_output=True, text=True).stdout.strip()
        memory = sysctl("hw.memsize")
        info = {"os": f"macOS {version}", "cpu": sysctl("machdep.cpu.brand_string"), "cores": sysctl("hw.ncpu"),
                "memoryGB": round(int(memory) / 2**30) if memory.isdigit() else None,
                "model": sysctl("hw.model")}
    if os.environ.get("GITHUB_ACTIONS"):
        info["where"] = f"GitHub Actions {os.environ.get('RUNNER_OS', '')} runner ({os.environ.get('ImageOS', '')})".strip()
    return info


WINDOWS_SWIFT = """
import CoreGraphics
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in list where (w["kCGWindowLayer"] as? Int) == 0 {
    print(w["kCGWindowOwnerName"] ?? "?", w["kCGWindowName"] ?? "", w["kCGWindowBounds"] ?? "")
}
"""


def diagnose(browser, suite, folder, delay):
    """A small screenshot, the windows on screen and 5 seconds of `sample` of the browser's own
    process and of its busiest helper, to see where time goes while a suite runs."""
    folder = pathlib.Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    stem = folder / f"{browser.id}-{suite}-{delay}s"
    windows = subprocess.run(["swift", "-"], input=WINDOWS_SWIFT, capture_output=True, text=True)
    (folder / f"{stem.name}-windows.txt").write_text(windows.stdout + windows.stderr[-500:])
    subprocess.run(["screencapture", "-x", "-t", "jpg", f"{stem}.jpg"], check=False)
    subprocess.run(["sips", "-Z", "900", f"{stem}.jpg"], capture_output=True, check=False)
    pids = browser.pids()
    main = [pid for pid in pids if browser.is_main(processes().get(pid, ""))]
    out = subprocess.run(["ps", "-o", "pid=,%cpu=,comm=", "-p", ",".join(map(str, pids))],
                         capture_output=True, text=True).stdout if pids else ""
    (folder / f"{stem.name}-ps.txt").write_text(out)
    busiest = sorted((line.split(None, 2) for line in out.splitlines() if line.strip()),
                     key=lambda f: -float(f[1]) if len(f) > 1 else 0)
    helper = next((int(f[0]) for f in busiest if int(f[0]) not in main), None)
    for name, pid in (("app", main[0] if main else None), ("busiest-helper", helper)):
        if pid:
            subprocess.run(["sample", str(pid), "5", "-file", f"{stem}-{name}.sample.txt"],
                           capture_output=True, check=False)


def run(args):
    suites_dir = pathlib.Path(args.suites)
    koru_args = shlex.split(args.koru_args)
    chosen = [b.strip() for b in args.browsers.split(",") if b.strip()]
    urls = [line.strip() for line in (HERE / "tabs.txt").read_text().splitlines()
            if line.strip() and not line.startswith("#")][: args.tabs]
    server = Server(suites_dir)
    report = {
        "date": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
        "quick": args.quick,
        "machine": machine(),
        "suites": {name: {"title": spec["title"], "branch": spec["branch"],
                          "commit": git("rev-parse", "--short", "HEAD", cwd=suites_dir / name)
                          if (suites_dir / name / ".git").exists() else ""}
                   for name, spec in SUITES.items()},
        "tabs": len(urls),
        "browsers": [],
    }
    tests = [t for t in args.tests.split(",") if t]
    for browser_id in chosen:
        koru = browser_id == "koru"
        browser = Browser(browser_id, args.koru_app if koru else None, koru_args if koru else ())
        info = browser.info()
        info.pop("executable", None)
        entry = {"id": browser_id, "name": browser.name, "engine": browser.spec["engine"], **info, "results": {}}
        if koru and koru_args:
            entry["args"] = koru_args
        report["browsers"].append(entry)
        if not browser.installed():
            entry["error"] = "not installed"
            say(f"{browser.name}: not installed, skipped")
            continue
        for suite in [t for t in tests if t in SUITES]:
            say(f"{browser.name}: {SUITES[suite]['title']}")
            server.drain()
            try:
                url = server.url(suite, args.quick)
                if args.warm:
                    # As people use a browser: not its first minute, when it sets itself up, and
                    # a page opened in it while it runs (a new tab), as a link from another app does.
                    browser.launch(server.hello("warm"))
                    browser.settle()
                    server.drain()
                    browser.open(url)
                else:
                    browser.launch(url)
                if args.diagnose:
                    for delay in (20, 60):
                        timer = threading.Timer(delay, diagnose, (browser, suite, args.diagnose, delay))
                        timer.daemon = True
                        timer.start()
                result = server.wait(suite, SUITES[suite]["timeout"] // (3 if args.quick else 1),
                                     nudge=lambda: browser.open(url))
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
                result = {"error": f"couldn't start: {error}"}
            if "error" in result and args.screenshots:
                pathlib.Path(args.screenshots).mkdir(parents=True, exist_ok=True)
                subprocess.run(["screencapture", "-x", str(pathlib.Path(args.screenshots) / f"{browser_id}-{suite}.png")],
                               check=False)
            browser.quit()
            result.pop("suite", None)
            result.pop("received", None)
            entry["results"][suite] = result
            say(f"  {result.get('score', result.get('error'))}")
            write(report, args.output)
        if "launch" in tests:
            say(f"{browser.name}: launch")
            try:
                entry["results"]["launch"] = measure_launch(browser, server, 3 if args.quick else 5)
            except subprocess.SubprocessError as error:
                browser.quit()
                entry["results"]["launch"] = {"error": f"couldn't start: {error}"}
            say(f"  {entry['results']['launch']}")
            write(report, args.output)
        if "memory" in tests:
            say(f"{browser.name}: {len(urls)} tabs")
            try:
                memory, energy = measure_tabs(browser, urls, args.settle, args.energy)
            except subprocess.SubprocessError as error:
                browser.quit()
                memory = energy = {"error": f"couldn't start: {error}"}
            entry["results"]["memory"], entry["results"]["energy"] = memory, energy
            say(f"  {memory.get('totalMB', memory.get('error'))} MB, energy impact {energy.get('energyImpact')}")
            write(report, args.output)
    server.stop()
    write(report, args.output)


def write(report, path):
    pathlib.Path(path).write_text(json.dumps(report, indent=2) + "\n")


def serve(args):
    server = Server(args.suites)
    for name in SUITES:
        say(f"{SUITES[name]['title']}: {server.url(name)}")
    say("Open one in any browser. Scores print here as they finish. Ctrl-C to stop.")
    try:
        while True:
            say(json.dumps(server.results.get()))
    except KeyboardInterrupt:
        server.stop()


def battery(args):
    """Manual battery test: unplug the Mac, then run this for each browser on the same video."""
    def level():
        out = subprocess.run(["pmset", "-g", "batt"], capture_output=True, text=True).stdout
        match = re.search(r"(\d+)%", out)
        return (int(match.group(1)) if match else None), "AC Power" in out

    start, plugged = level()
    if start is None:
        sys.exit("No battery found.")
    if plugged:
        sys.exit("Unplug the power adapter first.")
    browser = Browser(args.browser, args.app)
    browser.launch(args.url)
    say(f"{browser.name}: {start}% at start. Keep the window in front, screen brightness fixed.")
    log = []
    for minute in range(1, args.minutes + 1):
        time.sleep(60)
        percent, _ = level()
        log.append(percent)
        say(f"  {minute} min: {percent}%")
    browser.quit()
    used = start - (log[-1] if log else start)
    say(f"{browser.name}: used {used}% in {args.minutes} minutes ({used * 60 / args.minutes:.1f}% an hour).")


# MARK: Rendering

DOC_START = "<!-- results:start -->"
DOC_END = "<!-- results:end -->"

COLUMNS = [
    ("speedometer", "Speedometer 3.1", "higher", lambda r: r.get("score"), "{:.1f}"),
    ("jetstream", "JetStream 3", "higher", lambda r: r.get("score"), "{:.1f}"),
    ("motionmark", "MotionMark 1.3.1", "higher", lambda r: r.get("score"), "{:.0f}"),
    ("launch", "Launch", "lower", lambda r: r.get("warmMs"), "{:,.0f} ms"),
    ("memory", "Memory, 40 tabs", "lower", lambda r: r.get("totalMB"), "{:,.0f} MB"),
    ("energy", "Energy impact, idle", "lower", lambda r: r.get("energyImpact"), "{:.1f}"),
]


def table(report):
    browsers = report["browsers"]
    best = {}
    for key, _, better, value, _ in COLUMNS:
        values = [value(b["results"].get(key, {})) for b in browsers]
        values = [v for v in values if isinstance(v, (int, float))]
        if values:
            best[key] = max(values) if better == "higher" else min(values)
    header = "| Browser | " + " | ".join(f"{title} {'↑' if better == 'higher' else '↓'}"
                                         for _, title, better, _, _ in COLUMNS) + " |"
    lines = [header, "|---|" + "---:|" * len(COLUMNS)]
    notes = []
    for b in browsers:
        if b.get("error"):
            notes.append(f"{b['name']}: {b['error']}")
        version = b.get("version", "")
        if b["id"] == "koru" and b.get("build"):
            version = b["build"]
        cells = []
        for key, _, _, value, fmt in COLUMNS:
            result = b["results"].get(key, {})
            number = value(result)
            if isinstance(number, (int, float)):
                text = fmt.format(number)
                cells.append(f"**{text}**" if number == best.get(key) and len(browsers) > 1 else text)
            else:
                if not b.get("error"):
                    notes.append(f"{b['name']}, {key}: {result.get('error') or 'not run'}")
                cells.append("—")
        lines.append(f"| {b['name']} {version} ({b['engine']}) | " + " | ".join(cells) + " |")
    return lines, notes


def render(args):
    report = json.loads(pathlib.Path(args.results).read_text())
    lines, notes = table(report)
    m = report.get("machine", {})
    where = ", ".join(str(x) for x in [m.get("where"), m.get("os"), m.get("cpu"),
                                       f"{m['cores']} cores" if m.get("cores") else None,
                                       f"{m['memoryGB']} GB" if m.get("memoryGB") else None] if x)
    block = [DOC_START, "", f"Last run: {report['date'][:10]} on {where}."
             + (" Quick run (fewer iterations): not for comparison." if report.get("quick") else ""), ""]
    block += lines + [""]
    if notes:
        block += ["Not measured:", ""] + [f"- {n}" for n in notes] + [""]
    suites = report.get("suites", {})
    block.append("Suites: " + ", ".join(f"{s['title']} (`{s['branch']}` {s['commit']})" for s in suites.values()) + ".")
    block += ["", DOC_END]
    doc = pathlib.Path(args.doc)
    text = doc.read_text()
    start, end = text.index(DOC_START), text.index(DOC_END) + len(DOC_END)
    doc.write_text(text[:start] + "\n".join(block) + text[end:])
    site = pathlib.Path(args.site)
    site.parent.mkdir(parents=True, exist_ok=True)
    write(report, site)
    say("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("fetch")
    p.add_argument("--suites", required=True)
    p.set_defaults(func=fetch)
    p = sub.add_parser("run")
    p.add_argument("--suites", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--browsers", default=",".join(BROWSERS))
    p.add_argument("--tests", default="speedometer,jetstream,motionmark,launch,memory")
    p.add_argument("--koru-app", default=None, help="path to Koru.app (default /Applications/Koru.app)")
    p.add_argument("--koru-args", default="", help="extra launch arguments for Koru, e.g. '-SkipPageScripts adblock'")
    p.add_argument("--warm", action="store_true",
                   help="start each browser and wait until it is idle, then open the suite in it as a new tab")
    p.add_argument("--diagnose", default=None,
                   help="folder for screenshots, windows and a 5-second `sample` of each browser 20 and 60 seconds into a suite")
    p.add_argument("--quick", action="store_true", help="fewer iterations, to check the setup")
    p.add_argument("--screenshots", default=None, help="folder for a screenshot of each test that fails")
    p.add_argument("--tabs", type=int, default=TABS)
    p.add_argument("--settle", type=int, default=SETTLE_SECONDS)
    p.add_argument("--energy", type=int, default=ENERGY_SECONDS)
    p.set_defaults(func=run)
    p = sub.add_parser("install")
    p.add_argument("--browsers", required=True)
    p.set_defaults(func=install)
    p = sub.add_parser("list")
    p.add_argument("--tier", type=int, default=1)
    p.set_defaults(func=list_browsers)
    p = sub.add_parser("merge")
    p.add_argument("reports", nargs="+")
    p.add_argument("--output", required=True)
    p.set_defaults(func=merge)
    p = sub.add_parser("render")
    p.add_argument("results")
    p.add_argument("--doc", default=str(ROOT / "docs/BENCHMARKS.md"))
    p.add_argument("--site", default=str(ROOT / "benchmarks/browsers.json"), help="the JSON the website reads")
    p.set_defaults(func=render)
    p = sub.add_parser("serve")
    p.add_argument("--suites", required=True)
    p.set_defaults(func=serve)
    p = sub.add_parser("battery")
    p.add_argument("--browser", required=True, choices=list(BROWSERS))
    p.add_argument("--app", default=None)
    p.add_argument("--minutes", type=int, default=60)
    p.add_argument("--url", default="https://www.youtube.com/watch?v=aqz-KE-bpKQ")
    p.set_defaults(func=battery)
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
