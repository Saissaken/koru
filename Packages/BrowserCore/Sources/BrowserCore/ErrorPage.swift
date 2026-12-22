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
    /// An `http://` address Koru tried over HTTPS first (`HTTPSUpgrade`) and the site has no secure
    /// connection. Koru asks before loading it over HTTP, where anyone on the network can read it.
    case httpsUnavailable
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
        case .httpsUnavailable: "httpsUnavailable"
        case .httpStatus(let status): "http\(status)"
        case .crashed: "crashed"
        case .other(let code): "error\(code)"
        }
    }

    /// The picture at the top of its error page.
    public var symbol: ErrorPage.Symbol {
        switch self {
        case .offline: .offline
        case .crashed: .brokenPage
        default: .warning
        }
    }

    /// Worth trying again by itself once the Mac is back online.
    public var retriesWhenOnline: Bool {
        switch self {
        case .offline, .hostNotFound, .cannotConnect, .timedOut: true
        default: false
        }
    }

    /// The ways out its error page offers besides Try Again. Go Back whenever there is a page
    /// before, except after a crash, where Back would only find the same page; a search for an
    /// address that wasn't found; the certificate a site sent, when it sent one, and Visit Anyway
    /// when `canVisitAnyway` (see `CertificateExceptions.offersVisitAnyway`), always last; Continue
    /// over HTTP for a site without HTTPS; Clear Site Data for a redirect loop, which a stale
    /// cookie usually causes.
    /// `requiresHTTPS`: the site is on the HSTS preload list or asked for HTTPS this session, so
    /// a failed HTTPS attempt never offers plain HTTP (someone may be blocking it to downgrade).
    public func actions(for url: URL?, canGoBack: Bool, hasCertificate: Bool, canVisitAnyway: Bool = false,
                        requiresHTTPS: Bool = false) -> [ErrorPageAction] {
        var actions: [ErrorPageAction] = []
        if canGoBack, self != .crashed { actions.append(.goBack) }
        switch self {
        case .hostNotFound:
            if let host = url?.host, !host.isEmpty { actions.append(.search(host)) }
        case .insecureConnection:
            if hasCertificate { actions.append(.showCertificate) }
            if hasCertificate, canVisitAnyway { actions.append(.visitAnyway) }
        case .tooManyRedirects:
            if url?.host?.isEmpty == false { actions.append(.clearSiteData) }
        case .httpsUnavailable:
            if url?.scheme?.lowercased() == "http", url?.host?.isEmpty == false, !requiresHTTPS { actions.append(.continueOverHTTP) }
        default:
            break
        }
        return actions
    }
}

/// A button on an error page next to Try Again. Each one runs a command, so it does nothing a
/// person couldn't do from the command bar.
public enum ErrorPageAction: Equatable, Sendable {
    /// Back to the page before (`page.back`).
    case goBack
    /// The certificate the site sent, in the system viewer (`site.certificate`).
    case showCertificate
    /// A web search for the address that wasn't found (`tabs.open` with the search's address).
    case search(String)
    /// Opens the site despite its certificate, for this session (`site.visitAnyway`).
    case visitAnyway
    /// Loads a site that has no HTTPS over HTTP, for this site until Koru quits (`site.continueOverHTTP`).
    case continueOverHTTP
    /// Deletes the site's cookies and data in this profile, then loads it again (`site.clearData`).
    case clearSiteData

    /// The name the page's button carries. The page never says what to search for: Koru keeps that.
    public var identifier: String {
        switch self {
        case .goBack: "back"
        case .showCertificate: "certificate"
        case .search: "search"
        case .visitAnyway: "visitAnyway"
        case .continueOverHTTP: "continueOverHTTP"
        case .clearSiteData: "clearSiteData"
        }
    }

    /// The command the button runs. nil when the search engine can't make an address.
    public func invocation(searchEngine: SearchEngine) -> CommandInvocation? {
        switch self {
        case .goBack:
            CommandInvocation(.pageBack)
        case .showCertificate:
            CommandInvocation(.siteCertificate)
        case .search(let query):
            searchEngine.url(for: query).map { CommandInvocation(.tabsOpen, ["text": .string($0.absoluteString)]) }
        case .visitAnyway:
            CommandInvocation(.siteVisitAnyway)
        case .continueOverHTTP:
            CommandInvocation(.siteContinueOverHTTP)
        case .clearSiteData:
            CommandInvocation(.siteClearData)
        }
    }
}

/// A secondary button of an error page and its words, already translated.
public struct ErrorPageButton: Sendable, Equatable {
    public var action: ErrorPageAction
    public var title: String

    public init(_ action: ErrorPageAction, title: String) {
        self.action = action
        self.title = title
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
    /// The small line drawing above an error page's title, drawn inline so the page loads nothing.
    public enum Symbol: String, CaseIterable, Sendable {
        /// Wi-Fi waves with a slash through them.
        case offline
        /// An exclamation mark in a triangle.
        case warning
        /// A page torn in two.
        case brokenPage

        /// An SVG in `currentColor`, so it follows light and dark.
        public var svg: String {
            let paths = switch self {
            case .offline:
                """
                <path d="M2.5 9a14 14 0 0 1 19 0"/><path d="M5.5 12.5a9.5 9.5 0 0 1 13 0"/>\
                <path d="M8.75 16a5 5 0 0 1 6.5 0"/><circle cx="12" cy="19.25" r="1" fill="currentColor" stroke="none"/>\
                <path d="M4 3.5l16 17"/>
                """
            case .warning:
                """
                <path d="M10.3 4.2a2 2 0 0 1 3.4 0l7.6 13.3a2 2 0 0 1-1.7 3H4.4a2 2 0 0 1-1.7-3z"/>\
                <path d="M12 9.5v4.5"/><circle cx="12" cy="17.25" r="1" fill="currentColor" stroke="none"/>
                """
            case .brokenPage:
                """
                <path d="M6 11.5V4a1 1 0 0 1 1-1h7l4 4v4.5l-2 1.5-2-1.5-2 1.5-2-1.5-2 1.5z"/>\
                <path d="M14 3v4h4"/><path d="M6 16.5l2-1.5 2 1.5 2-1.5 2 1.5 2-1.5 2 1.5V20a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1z"/>
                """
            }
            return """
            <svg viewBox="0 0 24 24" width="48" height="48" fill="none" stroke="currentColor" stroke-width="1.5" \
            stroke-linecap="round" stroke-linejoin="round">\(paths)</svg>
            """
        }
    }

    /// A small page in the system font, light and dark, with a Try Again button and `buttons`
    /// beside it. It goes back to `url` by itself when the Mac comes back online, if
    /// `retriesWhenOnline`. The secondary buttons do nothing on their own: a script in Koru's
    /// own world, which the page can't reach, sends their clicks to the app (see
    /// PageController+ErrorActions.swift).
    public static func html(_ text: ErrorPageText, url: URL?, symbol: Symbol, retriesWhenOnline: Bool, buttons: [ErrorPageButton] = []) -> String {
        let address = url?.absoluteString ?? ""
        let target = javaScriptString(address)
        let secondary = buttons.map {
            "<button type=\"button\" class=\"secondary\" data-koru-action=\"\(escape($0.action.identifier))\">\(escape($0.title))</button>"
        }.joined()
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
        .symbol { height: 48px; opacity: .35; margin-bottom: 16px; }
        .symbol svg { display: block; margin: 0 auto; }
        h1 { font-size: 20px; font-weight: 600; margin: 0 0 8px; letter-spacing: -.01em; }
        p { margin: 0 0 6px; line-height: 1.45; opacity: .7; }
        .address { font-size: 12px; opacity: .45; word-break: break-all; -webkit-user-select: text; margin-bottom: 22px; }
        button { font: inherit; font-weight: 500; padding: 6px 18px; border-radius: 999px; border: 0;
                 background: AccentColor; color: AccentColorText; cursor: default; }
        button:hover { filter: brightness(1.05); }
        button:active { filter: brightness(.9); }
        button:focus { outline: none; }
        button:focus-visible { outline: 3px solid AccentColor; outline-offset: 2px; }
        .actions { display: flex; flex-wrap: wrap; justify-content: center; gap: 8px; }
        button.secondary { background: transparent; color: CanvasText; box-shadow: inset 0 0 0 1px rgba(128, 128, 128, .45); }
        button.secondary:hover { filter: none; background: rgba(128, 128, 128, .12); }
        button.secondary:active { filter: none; background: rgba(128, 128, 128, .22); }
        @media (prefers-contrast: more) {
          p, .address { opacity: 1; }
          button.secondary { box-shadow: inset 0 0 0 1px CanvasText; }
          .symbol { opacity: .6; }
        }
        @media (prefers-reduced-motion: no-preference) {
          main { animation: appear .2s ease-out both; }
          @keyframes appear { from { opacity: 0; transform: translateY(4px); } }
        }
        </style></head>
        <body><main>
        <div class="symbol" aria-hidden="true">\(symbol.svg)</div>
        <h1>\(escape(text.title))</h1>
        <p>\(escape(text.message))</p>
        <p class="address">\(escape(address))</p>
        <div class="actions"><button type="button" id="retry" autofocus>\(escape(text.retry))</button>\(secondary)</div>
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
