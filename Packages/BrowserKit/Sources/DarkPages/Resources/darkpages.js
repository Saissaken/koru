// Koru: decides whether Dark Reader darkens this page. Runs after Dark Reader, in the feature's own
// content world, with KORU_DARK_CONFIG ({ auto, sites, light }) defined before it.
// - A site the user set with Dark Mode for This Site is always dark, or never.
// - Otherwise, with auto on and the Mac in Dark Mode, a page is darkened when its background is light.
(function () {
    "use strict";
    const reader = DarkReader;
    reader.setFetchMethod(window.fetch);
    const theme = { brightness: 100, contrast: 95, sepia: 0 };
    const darkMac = window.matchMedia("(prefers-color-scheme: dark)");
    let config = KORU_DARK_CONFIG;
    let active = false;
    // What the page's own colors say: true light, false dark, null not checked.
    let pageIsLight = null;

    function site() {
        let host = location.hostname.toLowerCase().replace(/\.$/, "");
        if (host.startsWith("www.") && host.length > 4) host = host.slice(4);
        return host;
    }

    function siteMode() {
        let host = site();
        while (host) {
            const mode = config.sites[host];
            if (mode) return mode;
            const dot = host.indexOf(".");
            if (dot < 0) return null;
            host = host.slice(dot + 1);
        }
        return null;
    }

    function wanted() {
        const mode = siteMode();
        if (mode === "dark") return true;
        if (mode === "light") return false;
        if (!config.auto || !darkMac.matches) return false;
        if (pageIsLight !== null) return pageIsLight;
        return config.light.includes(site());
    }

    function apply() {
        const want = wanted();
        if (want === active) return;
        active = want;
        if (!want) {
            reader.disable();
        } else if (document.documentElement) {
            reader.enable(theme);
        } else {
            // Too early: Dark Reader needs the page's root element.
            const wait = new MutationObserver(() => {
                if (!document.documentElement) return;
                wait.disconnect();
                if (active) reader.enable(theme);
            });
            wait.observe(document, { childList: true });
        }
    }

    // MARK: Is the page light?

    function parseColor(text) {
        if (!text) return null;
        const numbers = (text.match(/-?[\d.]+%?/g) || []).map((n) => (n.endsWith("%") ? parseFloat(n) / 100 : parseFloat(n)));
        if (text.startsWith("rgb")) {
            if (numbers.length < 3) return null;
            return { r: numbers[0] / 255, g: numbers[1] / 255, b: numbers[2] / 255, a: numbers.length > 3 ? numbers[3] : 1 };
        }
        if (text.startsWith("color(")) {
            // color(srgb 1 1 1 / 0.5) and display-p3: channels are 0…1.
            if (numbers.length < 3) return null;
            return { r: numbers[0], g: numbers[1], b: numbers[2], a: numbers.length > 3 ? numbers[3] : 1 };
        }
        return null;
    }

    function luminance(c) {
        const channel = (v) => (v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4));
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
    }

    // The first background at least half opaque, from an element up to the page.
    function backgroundOf(element) {
        for (let node = element; node && node.nodeType === 1; node = node.parentElement) {
            const style = getComputedStyle(node);
            const color = parseColor(style.backgroundColor);
            if (color && color.a >= 0.5) return color;
        }
        // Nothing painted: the canvas, dark only when the page asks for a dark scheme and gets it.
        const meta = document.querySelector('meta[name="color-scheme"]');
        const scheme = (getComputedStyle(document.documentElement).colorScheme || "") + " " + (meta ? meta.content : "");
        return scheme.includes("dark") && (darkMac.matches || !scheme.includes("light")) ? { r: 0.07, g: 0.07, b: 0.07, a: 1 } : { r: 1, g: 1, b: 1, a: 1 };
    }

    function measure() {
        if (!document.body) return null;
        const w = window.innerWidth, h = window.innerHeight;
        const points = w > 0 && h > 0
            ? [[0.5, 0.5], [0.2, 0.25], [0.8, 0.25], [0.2, 0.75], [0.8, 0.75]].map(([x, y]) => document.elementFromPoint(x * w, y * h))
            : [];
        const elements = points.filter(Boolean);
        if (elements.length === 0) elements.push(document.body);
        const light = elements.filter((e) => luminance(backgroundOf(e)) > 0.4).length;
        return light * 2 > elements.length;
    }

    function check() {
        // Once darkened, the page's colors are Dark Reader's: nothing to learn from them.
        if (active) return;
        const light = measure();
        if (light === null) return;
        const changed = light !== pageIsLight;
        pageIsLight = light;
        // Only worth remembering when it decides something: auto on and the Mac dark.
        if (changed && config.auto && darkMac.matches) {
            try { window.webkit.messageHandlers.koruDarkPages.postMessage({ site: site(), light }); } catch (e) {}
        }
        apply();
    }

    function checkSoon() {
        if (siteMode() !== null) return;
        if (document.readyState === "loading") {
            document.addEventListener("DOMContentLoaded", check, { once: true });
        } else {
            check();
        }
        // Pages drawn by scripts get their colors late.
        window.addEventListener("load", () => setTimeout(check, 300), { once: true });
    }

    // For Koru: new choices, and what the page shows now.
    window.__koruDarkPages = {
        update(next) {
            config = next;
            apply();
            if (!active && siteMode() === null) check();
            return active;
        },
        state() {
            return JSON.stringify({ site: site(), isDark: active, pageIsLight });
        },
    };

    darkMac.addEventListener("change", () => {
        apply();
        if (!active) check();
    });

    apply();
    checkSoon();
})();
