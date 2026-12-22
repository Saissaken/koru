import Foundation

/// An element an agent found: `e12` in the page itself, `f2:e12` in the page's frame number 2.
/// Frame numbers stay the same while the frame is there; refs are lost when it navigates.
public struct PageRef: Hashable, Sendable, CustomStringConvertible {
    /// 0 is the page itself.
    public var frame: Int
    /// The ref inside that frame, like `e12`.
    public var element: String

    public init(frame: Int, element: String) {
        self.frame = frame
        self.element = element
    }

    /// Nil for `f:e1`, `fx:e1`, `f2:` and the like.
    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.hasPrefix("f"), let colon = text.firstIndex(of: ":") else {
            self.init(frame: 0, element: text)
            return
        }
        let element = String(text[text.index(after: colon)...])
        guard let frame = Int(text[text.index(after: text.startIndex)..<colon]), frame > 0, !element.isEmpty, !element.contains(":") else {
            return nil
        }
        self.init(frame: frame, element: element)
    }

    public var description: String { frame == 0 ? element : "f\(frame):\(element)" }
}

/// A point in CSS pixels.
public struct PagePoint: Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    /// Reads `{"x":…,"y":…}`.
    public init?(_ value: JSONValue?) {
        guard let x = value?["x"]?.number, let y = value?["y"]?.number else { return nil }
        self.init(x: x, y: y)
    }

    /// The middle of a `box` from the script (`{"x","y","width","height"}`).
    public init?(centerOf box: JSONValue?) {
        guard let x = box?["x"]?.number, let y = box?["y"]?.number,
              let width = box?["width"]?.number, let height = box?["height"]?.number else { return nil }
        self.init(x: x + width / 2, y: y + height / 2)
    }

    static func + (a: PagePoint, b: PagePoint) -> PagePoint { PagePoint(x: a.x + b.x, y: a.y + b.y) }
}

/// What one frame said about itself (`PageAction.layoutInput`, and part of every `find` answer).
public struct PageFrameLayout: Hashable, Sendable {
    /// Different for each document, so a frame reached twice is seen once.
    public var token: String
    /// Indexes into `window.frames` from the top: `[]` is the page itself, `[2, 0]` is
    /// `top.frames[2].frames[0]`. Nil when the frame can't tell (frames inside shadow roots).
    public var path: [Int]?
    public var url: String?
    public var viewportWidth: Double?
    public var viewportHeight: Double?
    /// Where each visible child frame's page starts in this frame's viewport, by index in `window.frames`.
    public var children: [Int: PagePoint]
    /// The child frame that holds the focus, if one does.
    public var focused: Int?

    public init(token: String, path: [Int]?, url: String? = nil, viewportWidth: Double? = nil, viewportHeight: Double? = nil,
                children: [Int: PagePoint] = [:], focused: Int? = nil) {
        self.token = token
        self.path = path
        self.url = url
        self.viewportWidth = viewportWidth
        self.viewportHeight = viewportHeight
        self.children = children
        self.focused = focused
    }

    public init?(_ answer: JSONValue?) {
        guard let frame = answer?["frame"], let token = frame["token"]?.stringValue else { return nil }
        var path: [Int]?
        if case .array(let items)? = frame["path"] {
            let indexes = items.compactMap(\.intValue)
            path = indexes.count == items.count ? indexes : nil
        }
        var children: [Int: PagePoint] = [:]
        if case .array(let items)? = answer?["children"] {
            for item in items {
                if let index = item["index"]?.intValue, let origin = PagePoint(item) { children[index] = origin }
            }
        }
        self.init(
            token: token, path: path, url: frame["url"]?.stringValue,
            viewportWidth: answer?["viewport"]?["width"]?.number, viewportHeight: answer?["viewport"]?["height"]?.number,
            children: children, focused: answer?["focused"]?.intValue
        )
    }
}

/// Where a frame sits in the page.
public enum PageFramePlacement: Hashable, Sendable {
    /// Its page starts here, in the main viewport.
    case placed(PagePoint)
    /// Its iframe, or one around it, can't be seen.
    case hidden
    /// Koru can't tell, so boxes stay out of the answer.
    case unknown
}

/// Page tools across frames. Every frame of a page, cross-origin ones too, runs `PageAction.script`
/// on its own; WebEngine learns of each frame from `helloScript` and combines their answers here.
public enum PageFrames {
    /// The message each frame sends to say it's there.
    public static let messageName = "koruAgentFrame"

    /// Runs at the start of every frame but the page itself, in a Koru script world the page can't
    /// see (the page signals' one, which every frame has anyway). It says hello again when a frame
    /// comes back from the back-forward cache.
    public static let helloScript = """
    (() => {
      if (window === window.top) return;
      const hello = () => { try { window.webkit.messageHandlers.\(messageName).postMessage(0); } catch (e) {} };
      hello();
      addEventListener('pageshow', (e) => { if (e.persisted) hello(); });
    })();
    """

    /// The layouts in a set of answers, by frame number.
    public static func layouts(_ answers: [Int: JSONValue]) -> [Int: PageFrameLayout] {
        answers.compactMapValues { PageFrameLayout($0) }
    }

    /// Frames that answered with a document another frame already answered with: the same frame
    /// reached twice. The lowest number stays.
    public static func duplicates(in answers: [Int: JSONValue]) -> [Int] {
        var seen = Set<String>()
        return answers.keys.sorted().filter { frame in
            guard let token = PageFrameLayout(answers[frame])?.token else { return false }
            return !seen.insert(token).inserted
        }
    }

    /// The frame with this path. The lowest number wins.
    public static func frame(at path: [Int], in layouts: [Int: PageFrameLayout]) -> Int? {
        layouts.keys.sorted().first { layouts[$0]?.path == path }
    }

    /// Where a frame's page starts in the main viewport: the sum of the iframes' offsets around it.
    /// Ignores CSS transforms and zoom on iframes.
    public static func placement(of frame: Int, in layouts: [Int: PageFrameLayout]) -> PageFramePlacement {
        guard let path = layouts[frame]?.path else { return .unknown }
        var origin = PagePoint(x: 0, y: 0)
        for depth in path.indices {
            guard let parent = self.frame(at: Array(path[..<depth]), in: layouts), let layout = layouts[parent] else { return .unknown }
            guard let offset = layout.children[path[depth]] else { return .hidden }
            origin = origin + offset // swiftlint:disable:this shorthand_operator - PagePoint has no +=
        }
        return .placed(origin)
    }

    /// The frame that holds the focus: follows focused iframes down from the page itself.
    public static func focusedFrame(in layouts: [Int: PageFrameLayout]) -> Int {
        var frame = 0
        for _ in 0..<16 {
            guard let layout = layouts[frame], let child = layout.focused, let path = layout.path,
                  let next = self.frame(at: path + [child], in: layouts) else { break }
            frame = next
        }
        return frame
    }

    /// One `page.find` answer from every frame's answer: elements of hidden frames left out, refs
    /// and boxes made to work from the page itself, best matches first (the page's own first among
    /// equals). The page's own error, like a bad selector, is the agent's.
    public static func mergeFind(_ answers: [Int: JSONValue], limit: Int) throws -> JSONValue {
        _ = try PageAction.details(of: answers[0])
        let known = layouts(answers)
        var count = 0
        var found: [(score: Double, element: JSONValue)] = []
        for frame in answers.keys.sorted() {
            guard let answer = answers[frame], answer["ok"] == .bool(true) else { continue }
            let place = placement(of: frame, in: known)
            guard place != .hidden else { continue }
            count += min(max(answer["count"]?.intValue ?? 0, 0), Int(UInt32.max))
            guard case .array(let elements)? = answer["elements"] else { continue }
            for element in elements {
                found.append((element["score"]?.number ?? 0, adjust(element: element, frame: frame, placement: place, layouts: known)))
            }
        }
        let ranked = found.enumerated()
            .sorted { ($0.element.score, -$0.offset) > ($1.element.score, -$1.offset) }
            .map(\.element.element)
        return .object(["count": .number(Double(count)), "elements": .array(Array(ranked.prefix(limit)))])
    }

    /// The best element of a merged `find` answer.
    public static func first(in merged: JSONValue) -> PageRef? {
        guard case .array(let elements)? = merged["elements"], let ref = elements.first?["ref"]?.stringValue else { return nil }
        return PageRef(ref)
    }

    /// One frame's answer to click, type or scroll, as the agent sees it: refs and boxes made to
    /// work from the page itself, Koru's own bookkeeping left out.
    public static func adjust(_ details: [String: JSONValue], frame: Int, layouts: [Int: PageFrameLayout]) -> [String: JSONValue] {
        var details = details
        for key in ["frame", "viewport", "children", "focused", "point", "hit", "token", "ready", "ref"] { details[key] = nil }
        let place: PageFramePlacement = frame == 0 ? .placed(PagePoint(x: 0, y: 0)) : placement(of: frame, in: layouts)
        for key in ["clicked", "typed", "scrolledTo"] {
            if let element = details[key] { details[key] = adjust(element: element, frame: frame, placement: place, layouts: layouts) }
        }
        return details
    }

    static func adjust(element: JSONValue, frame: Int, placement: PageFramePlacement, layouts: [Int: PageFrameLayout]) -> JSONValue {
        guard case .object(var d) = element else { return element }
        d["score"] = nil
        guard frame != 0 else { return .object(d) }
        if let ref = d["ref"]?.stringValue { d["ref"] = .string(PageRef(frame: frame, element: ref).description) }
        if let url = layouts[frame]?.url { d["frame"] = .string(url) }
        switch placement {
        case .placed(let origin):
            guard case .object(var box)? = d["box"], let x = box["x"]?.number, let y = box["y"]?.number else { break }
            box["x"] = .number((x + origin.x).rounded())
            box["y"] = .number((y + origin.y).rounded())
            d["box"] = .object(box)
            if d["onScreen"] == .bool(true), let main = layouts[0], let width = main.viewportWidth, let height = main.viewportHeight,
               let boxWidth = box["width"]?.number, let boxHeight = box["height"]?.number {
                let left = x + origin.x, top = y + origin.y
                d["onScreen"] = .bool(left + boxWidth > 0 && top + boxHeight > 0 && left < width && top < height)
            }
        case .hidden, .unknown:
            d["box"] = nil
            d["onScreen"] = nil
        }
        return .object(d)
    }

    /// `page.read`'s text: the page's own, then each visible frame's, under its address.
    public static func text(main: String, answers: [Int: JSONValue], marker: String) -> String {
        combine(main: main, answers: answers, key: "text", refs: false, marker: marker)
    }

    /// What `page.read` or `page.snapshot` shows: the page's own answer, then each visible frame's
    /// under its address. A snapshot's refs in a frame become refs that work from the page, like `f2:e12`.
    /// `marker` is the read's code (`PageReading.newMarker()`): a frame's line carries it, so a page
    /// that writes a frame line of its own can't pass its text off as another site's.
    public static func content(_ kind: PageReadKind, answers: [Int: JSONValue], marker: String) -> String {
        let main = answers[0]?[kind.rawValue]?.stringValue ?? ""
        return combine(main: main.trimmingCharacters(in: .whitespacesAndNewlines), answers: answers, key: kind.rawValue,
                       refs: kind == .snapshot, marker: marker)
    }

    private static func combine(main: String, answers: [Int: JSONValue], key: String, refs: Bool, marker: String) -> String {
        let known = layouts(answers)
        var text = main
        for frame in answers.keys.sorted() where frame != 0 {
            guard placement(of: frame, in: known) != .hidden,
                  var frameText = answers[frame]?[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !frameText.isEmpty else { continue }
            if refs { frameText = frameText.replacingOccurrences(of: "[ref=e", with: "[ref=f\(frame):e") }
            text += (text.isEmpty ? "" : "\n\n") + PageReading.frameLine(marker, url: known[frame]?.url ?? "") + "\n" + frameText
        }
        return text
    }

    /// A point of the main viewport, in CSS pixels, as a point of the web view counted from its
    /// top left. Nil outside the view.
    public static func viewPoint(_ point: PagePoint, zoom: Double, width: Double, height: Double) -> PagePoint? {
        guard zoom > 0 else { return nil }
        let p = PagePoint(x: point.x * zoom, y: point.y * zoom)
        guard p.x >= 0, p.y >= 0, p.x < width, p.y < height else { return nil }
        return p
    }
}

private extension JSONValue {
    var number: Double? {
        if case .number(let n) = self { return n }
        return nil
    }
}
