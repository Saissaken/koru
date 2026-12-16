import Foundation

/// Which web platform features a page sees in Koru. The smoke test runs `script` on a real HTTPS
/// page and checks the answer with `missing(in:safariMajor:)`, so a change to the engine setup
/// that switches a feature off fails CI instead of breaking sites. docs/audits/COMPAT_AUDIT.md
/// says what each one is for.
public enum WebPlatformProbe {
    public struct Feature: Sendable, Hashable {
        /// The key in the script's answer.
        public let id: String
        /// What sites use it for, for the smoke test's log.
        public let usedFor: String
        /// The first Safari version (major) whose WebKit has it; nil means report only. Report-only
        /// features depend on the Mac's hardware or on an Apple entitlement, so CI can't require them.
        public let requiredSince: Int?
        /// The JavaScript expression that is true when the page has it.
        public let test: String

        init(_ id: String, _ usedFor: String, since: Int?, _ test: String) {
            self.id = id
            self.usedFor = usedFor
            requiredSince = since
            self.test = test
        }
    }

    public static let features: [Feature] = [
        // Apps and offline
        .init("serviceWorker", "offline web apps, Gmail, Docs", since: 18, "'serviceWorker' in navigator"),
        .init("indexedDB", "app data: Notion, Figma, Slack", since: 18, "typeof indexedDB === 'object'"),
        .init("opfs", "fast local files: Photopea, SQLite in the page", since: 18, "typeof navigator.storage?.getDirectory === 'function'"),
        .init("webAssembly", "Figma, Photopea, Google Earth", since: 18, "typeof WebAssembly === 'object'"),
        .init("sharedArrayBuffer", "Wasm threads, when the page is cross-origin isolated", since: nil, "typeof SharedArrayBuffer === 'function'"),
        .init("webLocks", "tabs of one app sharing work", since: 18, "typeof navigator.locks?.request === 'function'"),
        .init("broadcastChannel", "tabs of one app talking", since: 18, "typeof BroadcastChannel === 'function'"),
        .init("compressionStream", "uploads and exports", since: 18, "typeof CompressionStream === 'function'"),
        // Media and calls
        .init("webRTC", "Meet, Zoom, Teams, Discord calls", since: 18, "typeof RTCPeerConnection === 'function'"),
        .init("getUserMedia", "camera and microphone", since: 18, "typeof navigator.mediaDevices?.getUserMedia === 'function'"),
        .init("getDisplayMedia", "screen sharing in calls", since: 18, "typeof navigator.mediaDevices?.getDisplayMedia === 'function'"),
        .init("mediaSource", "YouTube, Twitch, streaming", since: 18, "typeof (window.ManagedMediaSource || window.MediaSource) === 'function'"),
        .init("encryptedMedia", "Netflix, Spotify, Apple TV (FairPlay)", since: 18, "typeof navigator.requestMediaKeySystemAccess === 'function'"),
        .init("videoDecoder", "WebCodecs: editors, cloud gaming, calls", since: 18, "typeof VideoDecoder === 'function'"),
        .init("audioEncoder", "WebCodecs audio: recorders, editors", since: 26, "typeof AudioEncoder === 'function'"),
        .init("pictureInPicture", "video in a floating window", since: nil, "document.pictureInPictureEnabled === true || typeof HTMLVideoElement.prototype.webkitSetPresentationMode === 'function'"),
        .init("fullscreen", "video and games full screen", since: 18, "document.fullscreenEnabled === true"),
        .init("webAudio", "music apps, games, calls", since: 18, "typeof AudioContext === 'function'"),
        // Graphics
        .init("webGL2", "maps, Figma, 3D", since: 18, "!!document.createElement('canvas').getContext('webgl2')"),
        .init("webGPU", "AI in the page, 3D, Figma's new renderer (macOS 26 and later)", since: nil, "'gpu' in navigator"),
        .init("offscreenCanvas", "smooth drawing apps", since: 18, "typeof OffscreenCanvas === 'function'"),
        // Network
        .init("webSocket", "chat, live docs", since: 18, "typeof WebSocket === 'function'"),
        .init("webTransport", "low-latency streams (Safari 26.4)", since: nil, "typeof WebTransport === 'function'"),
        // Sign-in and payments
        .init("webAuthn", "passkeys and security keys (work only with Apple's browser entitlement)", since: 18, "typeof PublicKeyCredential === 'function'"),
        .init("credentialManagement", "sign-in helpers", since: 18, "typeof navigator.credentials?.get === 'function'"),
        .init("paymentRequest", "checkout pages", since: nil, "typeof PaymentRequest === 'function'"),
        // System
        .init("clipboardAsync", "copy and paste buttons in apps", since: 18, "typeof navigator.clipboard?.write === 'function' && typeof ClipboardItem === 'function'"),
        .init("notifications", "Gmail, Slack, calendars (Koru's bridge)", since: 18, "typeof Notification === 'function'"),
        .init("pushManager", "push with the tab closed (not available to apps other than Safari)", since: nil, "typeof PushManager === 'function'"),
        .init("share", "Share buttons", since: nil, "typeof navigator.share === 'function'"),
        .init("fileSystemAccess", "showOpenFilePicker (WebKit declines it; sites fall back to uploads)", since: nil, "typeof window.showOpenFilePicker === 'function'"),
        .init("screenWakeLock", "slides, recipes, video", since: 18, "typeof navigator.wakeLock?.request === 'function'"),
        // Layout and UI
        .init("popover", "menus and pickers", since: 18, "typeof HTMLElement.prototype.showPopover === 'function'"),
        .init("dialog", "modal windows", since: 18, "typeof HTMLDialogElement === 'function'"),
        .init("viewTransitions", "page transitions", since: 18, "typeof document.startViewTransition === 'function'"),
        .init("anchorPositioning", "tooltips and menus placed by CSS", since: 26, "CSS.supports('anchor-name', '--a')"),
        .init("containerQueries", "responsive components", since: 18, "CSS.supports('container-type', 'inline-size')"),
        .init("cssNesting", "modern stylesheets", since: nil, "CSS.supports('selector(&)')"),
        .init("hasSelector", "modern stylesheets", since: 18, "CSS.supports('selector(:has(a))')"),
    ]

    /// JavaScript that answers a JSON object: feature id → true or false. Each test runs on its
    /// own, so one that throws reads as false instead of hiding the rest.
    public static var script: String {
        let tests = features.map { feature in
            "  try { result[\(quoted(feature.id))] = !!(\(feature.test)); } catch (e) { result[\(quoted(feature.id))] = false; }"
        }
        return (["const result = {};"] + tests + ["return JSON.stringify(result);"]).joined(separator: "\n")
    }

    /// Reads the script's answer. Nil when it isn't the expected JSON.
    public static func parse(_ answer: String) -> [String: Bool]? {
        guard let data = answer.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Bool] else { return nil }
        return object
    }

    /// Required features the page didn't have, for this Safari version. A feature missing from the
    /// answer counts as missing.
    public static func missing(in answer: [String: Bool], safariMajor: Int) -> [Feature] {
        features.filter { feature in
            guard let since = feature.requiredSince, safariMajor >= since else { return false }
            return answer[feature.id] != true
        }
    }

    /// The major version in a Safari version like "26.2" or "18.4.1". Zero if there is none.
    public static func major(of version: String) -> Int {
        Int(version.split(separator: ".").first ?? "") ?? 0
    }

    private static func quoted(_ text: String) -> String {
        "'" + text.replacingOccurrences(of: "'", with: "\\'") + "'"
    }
}
