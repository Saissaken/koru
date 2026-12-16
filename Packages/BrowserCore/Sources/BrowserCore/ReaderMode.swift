import Foundation

/// Reader mode: the page's article alone, in the system font at a comfortable width, light or dark
/// with the Mac. Pure, so the script and its answers are checked on Linux. The Reader feature runs
/// `script(engine:)` in its own content world with Mozilla's Readability as the engine.
public enum ReaderMode {
    /// What the script did.
    public enum Outcome: Equatable, Sendable {
        /// The page now shows its article.
        case shown(title: String)
        /// The page already showed its article; reload it to get the original back.
        case restore
        /// Readability found no article.
        case noArticle

        /// Reads the script's JSON answer. Anything else means no article.
        public init(answer: String?) {
            struct Answer: Decodable {
                var state: String
                var title: String?
            }
            guard let answer, let decoded = try? JSONDecoder().decode(Answer.self, from: Data(answer.utf8)) else {
                self = .noArticle
                return
            }
            switch decoded.state {
            case "shown": self = .shown(title: decoded.title ?? "")
            case "restore": self = .restore
            default: self = .noArticle
            }
        }
    }

    /// The command's text result.
    public static func message(for outcome: Outcome) -> String {
        switch outcome {
        case .shown(let title) where !title.isEmpty: "Reader mode is on: \(title)."
        case .shown: "Reader mode is on."
        case .restore: "Reader mode is off."
        case .noArticle: "No article found on this page, so reader mode stays off."
        }
    }

    /// Marks the page while it shows the article, so the next toggle knows to restore it.
    public static let marker = "data-koru-reader"

    /// A function body for `callAsyncJavaScript`. It answers JSON: `{"state":"shown","title":…}`,
    /// `{"state":"restore"}` when the page already shows its article, or `{"state":"none"}`.
    /// `engine` is Readability.js; its declarations stay local to the function.
    public static func script(engine: String) -> String {
        prelude + "\n" + engine + "\n;\n" + finish
    }

    private static let prelude = #"""
    const root = document.documentElement;
    if (!root) return JSON.stringify({ state: "none" });
    if (root.hasAttribute("data-koru-reader")) return JSON.stringify({ state: "restore" });
    """#

    private static let finish = #"""
    let parsed = null;
    try { parsed = new Readability(document.cloneNode(true)).parse(); } catch (e) { parsed = null; }
    // A few words aren't an article: Readability accepts almost any page, so ask for a few lines of text.
    if (!parsed || !parsed.content || (parsed.textContent || "").trim().length < 200) return JSON.stringify({ state: "none" });

    const css = `
    :root { color-scheme: light dark; }
    html { background: #fbfbfa; color: #1d1d1f; -webkit-text-size-adjust: 100%; }
    body { margin: 0; font: 20px/1.6 -apple-system, BlinkMacSystemFont, system-ui, sans-serif; }
    main { max-width: 680px; margin: 0 auto; padding: 56px 28px 120px; overflow-wrap: break-word; }
    .koru-reader-title { font-size: 2em; line-height: 1.2; margin: 0 0 12px; font-weight: 700; }
    .koru-reader-byline { color: #6e6e73; font-size: .85em; margin: 0 0 36px; }
    article h1, article h2, article h3, article h4 { line-height: 1.3; margin: 1.6em 0 .6em; }
    article p, article ul, article ol, article blockquote, article figure, article pre, article table { margin: 0 0 1.1em; }
    img, video, svg, iframe, figure, table { max-width: 100%; }
    img, video { height: auto; border-radius: 6px; }
    figure { margin-left: 0; margin-right: 0; }
    figcaption { color: #6e6e73; font-size: .8em; margin-top: 6px; }
    a { color: #0066cc; text-decoration: none; }
    a:hover { text-decoration: underline; }
    blockquote { margin-left: 0; padding-left: 1em; border-left: 3px solid #d2d2d7; color: #424245; }
    pre, code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: .85em; }
    pre { padding: 14px 16px; overflow-x: auto; background: rgba(127, 127, 127, .12); border-radius: 8px; }
    hr { border: 0; border-top: 1px solid #d2d2d7; margin: 2em 0; }
    table { border-collapse: collapse; display: block; overflow-x: auto; }
    td, th { border: 1px solid #d2d2d7; padding: 6px 10px; }
    @media (prefers-color-scheme: dark) {
      html { background: #1c1c1e; color: #e5e5e7; }
      .koru-reader-byline, figcaption { color: #98989d; }
      a { color: #4da3ff; }
      blockquote { border-left-color: #48484a; color: #c7c7cc; }
      hr, td, th { border-color: #48484a; }
    }
    `;

    const make = (tag, props) => Object.assign(document.createElement(tag), props || {});
    const title = (parsed.title || document.title || "").trim();
    const lang = parsed.lang || root.getAttribute("lang") || "";
    const dir = parsed.dir || root.getAttribute("dir") || "";

    // The article's HTML, inert until it's placed, without scripts or inline handlers.
    const template = document.createElement("template");
    template.innerHTML = parsed.content;
    for (const element of template.content.querySelectorAll("script, style, link, meta, base")) element.remove();
    for (const element of template.content.querySelectorAll("*")) {
      for (const name of element.getAttributeNames()) {
        const lower = name.toLowerCase();
        const value = (element.getAttribute(name) || "").trim().toLowerCase();
        if (lower.startsWith("on") || lower === "style" || value.startsWith("javascript:")) element.removeAttribute(name);
      }
    }

    // Keep the page's own head and body elements, so observers on them (Dark Reader's) still see the change.
    const head = document.head || root.insertBefore(document.createElement("head"), root.firstChild);
    const body = document.body && document.body.tagName === "BODY" ? document.body : document.createElement("body");
    for (const node of Array.from(root.childNodes)) { if (node !== head) node.remove(); }
    root.appendChild(body);
    for (const element of [root, body]) for (const name of element.getAttributeNames()) element.removeAttribute(name);
    root.setAttribute("data-koru-reader", "");
    if (lang) root.setAttribute("lang", lang);
    if (dir) root.setAttribute("dir", dir);

    // darkreader-lock tells Dark Reader to leave the page alone: it has its own dark colors.
    head.replaceChildren(
      make("meta", { name: "darkreader-lock" }),
      make("meta", { name: "color-scheme", content: "light dark" }),
      make("meta", { name: "viewport", content: "width=device-width, initial-scale=1" }),
      make("title", { textContent: title }),
      make("style", { textContent: css })
    );
    // A page's Content Security Policy can refuse the style element; a constructed sheet still applies.
    try {
      const sheet = new CSSStyleSheet();
      sheet.replaceSync(css);
      document.adoptedStyleSheets = [sheet];
    } catch (e) {}

    const main = make("main");
    if (title) main.appendChild(make("h1", { className: "koru-reader-title", textContent: title }));
    const byline = [parsed.byline, parsed.siteName].map((part) => (part || "").trim()).filter(Boolean);
    const unique = byline.filter((part, index) => byline.indexOf(part) === index);
    if (unique.length) main.appendChild(make("p", { className: "koru-reader-byline", textContent: unique.join(" · ") }));
    const article = make("article");
    article.appendChild(template.content);
    main.appendChild(article);
    body.replaceChildren(main);
    window.scrollTo(0, 0);
    return JSON.stringify({ state: "shown", title: title });
    """#
}
