import Foundation

// When a page can't load, Koru shows why, in its own page, instead of leaving the tab blank.
// The classification and the HTML live here so they are tested on Linux; WebEngine supplies
// the translated words and shows the page.

/// Why a page couldn't be shown.
public enum PageFailure: Equatable, Sendable {
    case offline
    case hostNotFound
    case cannotConnect
    case timedOut
    case insecureConnection
    case badAddress
    case tooManyRedirects
    /// The server answered with an error and nothing to show.
    case httpStatus(Int)
    /// The page's web process crashed more than once in a short time.
    case crashed
    case other(code: Int)

    /// Errors that aren't failures: a navigation that was replaced, cancelled or turned into a download.
    public static func isIgnorable(domain: String, code: Int) -> Bool {
        switch (domain, code) {
        case ("NSURLErrorDomain", -999): true // cancelled, usually by a newer navigation
        case ("WebKitErrorDomain", 102): true // frame load interrupted by a policy change (downloads, our own redirects)
        case ("WebKitErrorDomain", 204): true // handled by a plug-in or media document
        default: false
        }
    }

    /// Classifies an `NSError` from WebKit or URLSession. nil when it isn't a failure.
    public init?(domain: String, code: Int) {
        guard !Self.isIgnorable(domain: domain, code: code) else { return nil }
        switch (domain, code) {
        case ("NSURLErrorDomain", -1009), ("NSURLErrorDomain", -1005), ("NSURLErrorDomain", -1020), ("NSURLErrorDomain", -1018), ("NSURLErrorDomain", -2000):
            self = .offline
        case ("NSURLErrorDomain", -1003), ("NSURLErrorDomain", -1006):
            self = .hostNotFound
        case ("NSURLErrorDomain", -1004):
            self = .cannotConnect
        case ("NSURLErrorDomain", -1001):
            self = .timedOut
        case ("NSURLErrorDomain", -1206...(-1200)):
            self = .insecureConnection
        case ("NSURLErrorDomain", -1000), ("NSURLErrorDomain", -1002), ("WebKitErrorDomain", 101), ("WebKitErrorDomain", 103):
            self = .badAddress
        case ("NSURLErrorDomain", -1007):
            self = .tooManyRedirects
        default:
            self = .other(code: code)
        }
    }

    /// A stable name for agents and logs.
    public var identifier: String {
        switch self {
        case .offline: "offline"
        case .hostNotFound: "hostNotFound"
        case .cannotConnect: "cannotConnect"
        case .timedOut: "timedOut"
        case .insecureConnection: "insecureConnection"
        case .badAddress: "badAddress"
        case .tooManyRedirects: "tooManyRedirects"
        case .httpStatus(let status): "http\(status)"
        case .crashed: "crashed"
        case .other(let code): "error\(code)"
        }
    }

    /// Worth trying again by itself once the Mac is back online.
    public var retriesWhenOnline: Bool {
        switch self {
        case .offline, .hostNotFound, .cannotConnect, .timedOut: true
        default: false
        }
    }
}

/// Decides what to do when a page's web process ends: reload it quietly, or, if it keeps
/// crashing, stop and show an error so a broken page can't loop forever.
public struct CrashPolicy: Sendable, Equatable {
    public var window: TimeInterval
    public var maxReloads: Int
    public private(set) var crashes: [Date] = []

    public init(window: TimeInterval = 600, maxReloads: Int = 2) {
        self.window = window
        self.maxReloads = maxReloads
    }

    /// Records a crash and answers whether to reload automatically.
    public mutating func shouldReload(after crashAt: Date = Date()) -> Bool {
        crashes = crashes.filter { crashAt.timeIntervalSince($0) < window } + [crashAt]
        return crashes.count <= maxReloads
    }

    public mutating func reset() { crashes = [] }
}

/// The words of an error page, already translated.
public struct ErrorPageText: Sendable, Equatable {
    public var title: String
    public var message: String
    public var retry: String

    public init(title: String, message: String, retry: String) {
        self.title = title
        self.message = message
        self.retry = retry
    }
}

public enum ErrorPage {
    /// A small page in the system font, light and dark, with a Try Again button. It goes back to
    /// `url` by itself when the Mac comes back online, if `retriesWhenOnline`.
    public static func html(_ text: ErrorPageText, url: URL?, symbol: String, retriesWhenOnline: Bool) -> String {
        let address = url?.absoluteString ?? ""
        let target = javaScriptString(address)
        return """
        <!DOCTYPE html>
        <html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="color-scheme" content="light dark">
        <meta name="koru-error" content="1">
        <title>\(escape(text.title))</title>
        <style>
        :root { color-scheme: light dark; }
        html, body { height: 100%; margin: 0; }
        body { font: 13px -apple-system, BlinkMacSystemFont, sans-serif; display: flex; align-items: center;
               justify-content: center; background: Canvas; color: CanvasText; -webkit-user-select: none; }
        main { max-width: 440px; padding: 32px; text-align: center; }
        .symbol { font-size: 44px; line-height: 1; opacity: .35; margin-bottom: 18px; }
        h1 { font-size: 20px; font-weight: 600; margin: 0 0 8px; letter-spacing: -.01em; }
        p { margin: 0 0 6px; line-height: 1.45; opacity: .7; }
        .address { font-size: 12px; opacity: .45; word-break: break-all; -webkit-user-select: text; margin-bottom: 22px; }
        button { font: inherit; font-weight: 500; padding: 5px 16px; border-radius: 6px; border: 0;
                 background: AccentColor; color: AccentColorText; cursor: default; }
        button:active { filter: brightness(.9); }
        </style></head>
        <body><main>
        <div class="symbol" aria-hidden="true">\(escape(symbol))</div>
        <h1>\(escape(text.title))</h1>
        <p>\(escape(text.message))</p>
        <p class="address">\(escape(address))</p>
        <button id="retry" autofocus>\(escape(text.retry))</button>
        </main>
        <script>
        (() => {
          const target = \(target);
          const retry = () => { if (target) location.replace(target); else location.reload(); };
          document.getElementById('retry').addEventListener('click', retry);
          \(retriesWhenOnline ? "addEventListener('online', retry);" : "")
        })();
        </script>
        </body></html>
        """
    }

    /// Escapes text for HTML content and attributes.
    public static func escape(_ text: String) -> String {
        // By scalar, not by Character: "<" can be part of a larger Character (after U+0600, before a
        // combining mark) that isn't equal to "<", yet the HTML parser still reads a "<".
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// A JavaScript string literal that is safe inside a <script> element.
    public static func javaScriptString(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "<": out += "\\u003C"
            case ">": out += "\\u003E"
            case "&": out += "\\u0026"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\u{2028}": out += "\\u2028"
            case "\u{2029}": out += "\\u2029"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04X", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}
