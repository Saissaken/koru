import Foundation

/// Known-hostile seeds: the pieces fuzzed inputs are made of, and whole inputs checked every run.
enum FuzzCorpus {
    static let wordCharacters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_.~")

    /// Pieces that break parsers: separators, escapes, bidi and zero-width characters, NUL,
    /// CRLF injection, percent-encoding, dot segments, markup and script.
    static let fragments: [String] = [
        "\r\n", "\r", "\n", "\r\n\r\n", "\0", "%00", "\u{202E}", "\u{202D}", "\u{2066}", "\u{2069}", "\u{200B}", "\u{200D}",
        "\u{200E}", "\u{FEFF}", "\u{2028}", "\u{2029}", "\u{0600}", "\u{0301}", "\u{0338}", "\u{FE0F}", "\u{E0041}",
        "\u{FFFD}", "\u{1F600}", "\u{1F1FA}\u{1F1F8}", "\u{0130}", "\u{00DF}", "\u{FB03}", "\u{05D0}", "\u{0627}",
        "../", "..\\", "..", ".", "/", "\\", "//", ":", "@", "#", "?", "&", "=", "+", "%", "%2e%2e%2f", "%2F", "%5C",
        "%zz", "%", "%e2%82", "%u202e", "<", ">", "\"", "'", "`", "&amp;", "&#x3c;", "<script>", "</script>", "<!--",
        "</title>", "<img src=x onerror=alert(1)>", "javascript:", "JaVaScRiPt:", "data:", "file:", "vbscript:", "about:",
        "xn--", "xn--80ak6aa92e", "xn--nxasmq6b", "${", "{{", "}}", "\\u0000", "\\ud800", "[", "]", "(", ")", "{", "}",
        "|", "^", "*", "$", ",", ";", "~", "!", "\t", " ", "\u{00A0}", "\u{3000}", "1e999", "-0", "9223372036854775808",
    ]

    /// Whole strings worth checking on every run.
    static let strings: [String] = [
        "", " ", "\0", "\u{202E}cod.exe", "invoice\u{202E}fdp.exe", ". .profile", "..", ".", "...", "../../etc/passwd",
        "a." + String(repeating: "b", count: 300), "x." + String(repeating: "y", count: 199), String(repeating: "\u{1F600}", count: 150) + ".pdf",
        "\u{0600}<script>alert(1)</script>", "\u{0600}</title><script>alert(1)</script>", "<\u{0338}script>",
        "javascript:alert(1)", " javascript:alert(document.cookie)", "\u{200B}javascript:alert(1)", "java\nscript:alert(1)",
        "file:///etc/passwd", "data:text/html,<script>alert(1)</script>", "about:blank", "localhost:@attacker.example",
        "example.com:80@attacker.example", "user:x@example.com", "127.0.0.1.attacker.example", "127.1", "0x7f.0.0.1",
        "http://[::1]/", "https://chatgpt.com.attacker.example", "https://chatgpt.com@attacker.example",
        "xn--80ak6aa92e.com", "\u{0430}pple.com", "example.com/\u{202E}gpj.exe", "\"https://example.com\"",
        "<https://example.com/a\nb>", "\u{201C}example.com\u{201D}", "cmd++", "\u{2318}\u{2318}", "ctrl+opt+shift+cmd+f20",
        "@@^", "^", "||^", "*^*", "@@|", "@@*$document", "##.ad", "example.com#@#.ad", "a.com,~b.com##div[class=\"x\\\"]",
        String(repeating: "(", count: 5_000), String(repeating: "\u{202E}", count: 1_000), String(repeating: "a", count: 100_000),
    ]

    /// Bytes that aren't UTF-8: lone surrogates, overlong forms, past U+10FFFF, cut sequences.
    static let invalidUTF8: [[UInt8]] = [
        [0xED, 0xA0, 0x80], [0xED, 0xBF, 0xBF], [0xC0, 0x80], [0xC0, 0xAF], [0xE0, 0x80, 0xAF], [0xF4, 0x90, 0x80, 0x80],
        [0xFF], [0xFE], [0x80], [0xE2, 0x82], [0xF0, 0x9F, 0x98], [0xC3],
    ]

    /// JSON numbers at the edges: overflow, underflow, negative zero, past Int64.
    static let numbers = [
        "1e999", "-1e999", "1e-400", "-0", "0", "-0.0", "9223372036854775807", "9223372036854775808", "-9223372036854775809",
        "18446744073709551616", "1e300", "-1e300", "1.5", "1e15", "999999999999999999999", "4294967296", "-1", "0.1", "2e2",
        "01", "+1", ".5", "1.", "NaN", "Infinity", "0x10",
    ]

    static let jsonKeys = [
        "jsonrpc", "id", "method", "params", "name", "arguments", "protocolVersion", "frame", "token", "path", "children",
        "index", "x", "y", "width", "height", "focused", "count", "elements", "ref", "box", "score", "ok", "viewport", "url",
        "onScreen", "text", "snapshot", "hostname", "a", "", "__proto__", "\u{0000}", "\u{202E}",
    ]

    static let hosts = [
        "example.com", "www.example.com", "localhost", "foo.localhost", "printer.local", "127.0.0.1", "127.255.255.255",
        "127.0.0.1.attacker.example", "127.evil.com", "127.", "::1", "[::1]", "[fe80::1]", "10.0.0.1", "192.168.1.1",
        "256.1.1.1", "a.github.io", "b.github.io", "x.co.uk", "y.co.uk", "news.bbc.co.uk", "shop.com.ar", "evil.com.ar",
        "chatgpt.com", "chatgpt.com.attacker.example", "evilchatgpt.com", "quick-words.trycloudflare.com",
        "xn--80ak6aa92e.com", "\u{0430}pple.com", "b\u{00FC}cher.de", "EXAMPLE.COM", "example.com.",
        ".example.com", "a..b", "-a.com", "a-.com", "1.2.3", "test", "router.lan", "x.internal", "a.test", "", ".",
        "api.openai.com", "api.trycloudflare.com",
    ]

    static let labels = [
        "www", "example", "com", "co", "uk", "github", "io", "local", "localhost", "test", "127", "0", "1", "255", "256",
        "999", "-", "a-b", "xn--p1ai", "api", "trycloudflare", "chatgpt", "openai", "org", "ar", "x",
    ]

    static let schemes = [
        "http://", "https://", "HTTP://", "HtTpS://", "file://", "ftp://", "javascript:", "data:", "about:", "", "//", "http:",
        "https:///", "ws://", "blob:https://",
    ]

    static let pathPieces = ["", "a", "..", "%2e%2e", "a%2Fb", "%00", "\u{202E}", "index.html", "a b", "~user", "%zz", "@"]

    static let queryNames = [
        "utm_source", "UTM_Campaign", "utm%5Fsource", "fbclid", "FBCLID", "gclid", "msclkid", "_hsenc", "__s", "_gl", "q",
        "id", "page", "utm", "utm_", "x", "", "fbclid%00", "%66bclid",
    ]

    static let queryValues = ["1", "", "a=b", "%26", "%zz", "a+b", "%E2%80%AE", "\u{202E}", "x#y", "%"]

    /// HTTP requests a server must answer carefully: smuggling, folding, odd framing.
    static let httpRequests: [String] = [
        "POST /s/mcp HTTP/1.1\r\nContent-Length: 4\r\nContent-Length: 4\r\n\r\nabcd",
        "POST /s/mcp HTTP/1.1\r\nContent-Length: 4\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\nContent-Length: 4\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked, identity\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: gzip, chunked\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding : chunked\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nX: 1\r\n Transfer-Encoding: chunked\r\n\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nX: a\nContent-Length: 5\r\n\r\nhello",
        "POST /s/mcp HTTP/1.1\r\nX: a\rContent-Length: 5\r\n\r\nhello",
        "POST /s/mcp HTTP/1.1\r\nContent-Length: 5\0\r\n\r\nhello",
        "POST /s/mcp HTTP/1.1\r\nContent-Length: -1\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nContent-Length: +5\r\n\r\nhello",
        "POST /s/mcp HTTP/1.1\r\nContent-Length: 99999999999999999999\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\nffffffff\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n-1\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n3\r\nabcX\r\n0\r\n\r\n",
        "POST /s/mcp HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0x3\r\nabc\r\n0\r\n\r\n",
        "GET http://attacker.example/ HTTP/1.1\r\n\r\n", "POST  /s/mcp HTTP/1.1\r\n\r\n", "POST /s/mcp HTTP/2\r\n\r\n",
        "\r\n\r\n", "POST /s/mcp HTTP/1.1\r\n: empty\r\n\r\n", "POST /s/mcp HTTP/1.1\r\nNoColon\r\n\r\n",
    ]
}
