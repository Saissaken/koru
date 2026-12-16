import Foundation

// Screenshots to the clipboard: an area, an element or the whole page, as a PNG.
// Pure, so the arguments, the geometry and the element script are checked on Linux.

/// What a screenshot covers.
public enum ScreenshotMode: String, CaseIterable, Hashable, Sendable {
    case area, element, page
}

/// A rectangle with its origin at the top left, in CSS pixels of the viewport or in points of the
/// web view (which is flipped, so the two only differ by the page zoom).
public struct ScreenshotRect: Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
}

/// One run of `screenshot.capture` or `screenshot.copyPage`, read from its arguments.
public enum ScreenshotRequest: Hashable, Sendable {
    /// The user picks on screen, starting in this mode.
    case pick(ScreenshotMode)
    /// `mode=area` without a rectangle: what the tab shows.
    case visible
    /// A rectangle in CSS pixels of the viewport.
    case area(ScreenshotRect)
    /// The first element matching a CSS selector, scrolled into view if needed.
    case element(selector: String)
    /// The whole scrolling page.
    case page

    /// - Parameter canPick: whether a person is there to pick an area or an element on screen.
    ///   Agents and the command line must say what to capture.
    public init(_ invocation: CommandInvocation, canPick: Bool) throws {
        if invocation.id == .screenshotCopyPage {
            self = .page
            return
        }
        let selector = invocation.string("selector")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let edges = ["x", "y", "width", "height"]
        let given = edges.filter { invocation.integer($0) != nil }

        var mode: ScreenshotMode?
        if let raw = invocation.string("mode") {
            guard let parsed = ScreenshotMode(rawValue: raw.lowercased()) else {
                throw CommandError.invalidValue("mode (\(ScreenshotMode.allCases.map(\.rawValue).joined(separator: ", ")))", raw)
            }
            mode = parsed
        } else if selector?.isEmpty == false {
            mode = .element
        } else if !given.isEmpty {
            mode = .area
        }
        if let selector, !selector.isEmpty, mode != .element {
            throw CommandError.unavailable("selector goes with mode=element.")
        }
        if !given.isEmpty, mode != .area {
            throw CommandError.unavailable("x, y, width and height go with mode=area.")
        }

        switch mode {
        case nil:
            guard canPick else { throw CommandError.missingArgument("mode") }
            self = .pick(.area)
        case .page:
            self = .page
        case .element:
            if let selector, !selector.isEmpty {
                self = .element(selector: selector)
            } else {
                guard canPick else { throw CommandError.missingArgument("selector") }
                self = .pick(.element)
            }
        case .area:
            if given.isEmpty {
                self = .visible
                return
            }
            if let missing = edges.first(where: { invocation.integer($0) == nil }) { throw CommandError.missingArgument(missing) }
            let x = invocation.integer("x") ?? 0, y = invocation.integer("y") ?? 0
            let width = invocation.integer("width") ?? 0, height = invocation.integer("height") ?? 0
            guard width > 0 else { throw CommandError.invalidValue("width", String(width)) }
            guard height > 0 else { throw CommandError.invalidValue("height", String(height)) }
            self = .area(ScreenshotRect(x: Double(x), y: Double(y), width: Double(width), height: Double(height)))
        }
    }
}

public enum ScreenshotGeometry {
    /// A drag shorter than this, in points, is a click, not a selection.
    public static let minimumDrag = 4.0
    /// The longest side of a full-page picture, in pixels.
    public static let maxPixelSide = 32_768.0
    /// The most pixels in a full-page picture (about 190 MB while it's drawn).
    public static let maxPixels = 48_000_000.0

    /// The rectangle a drag covers, whichever way it went, kept inside the view. Nil for a click.
    public static func dragRect(from: (x: Double, y: Double), to: (x: Double, y: Double),
                                viewWidth: Double, viewHeight: Double) -> ScreenshotRect? {
        let fromX = from.x, fromY = from.y, toX = to.x, toY = to.y
        let left = max(0, min(fromX, toX)), right = min(viewWidth, max(fromX, toX))
        let top = max(0, min(fromY, toY)), bottom = min(viewHeight, max(fromY, toY))
        guard right - left >= minimumDrag, bottom - top >= minimumDrag else { return nil }
        return ScreenshotRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// A rectangle in CSS pixels of the viewport, in points of the web view, cut to what's on
    /// screen. `cssViewportWidth` is the page's `innerWidth`: its ratio to the view's width is the zoom.
    /// Nil when nothing of it is on screen.
    public static func viewRect(_ css: ScreenshotRect, cssViewportWidth: Double,
                                viewWidth: Double, viewHeight: Double) -> ScreenshotRect? {
        let scale = cssViewportWidth > 0 && viewWidth > 0 ? viewWidth / cssViewportWidth : 1
        let left = max(0, css.x * scale), top = max(0, css.y * scale)
        let right = min(viewWidth, css.maxX * scale), bottom = min(viewHeight, css.maxY * scale)
        guard right - left >= 1, bottom - top >= 1 else { return nil }
        return ScreenshotRect(x: left, y: top, width: right - left, height: bottom - top)
    }

    /// Pixels per point for a full-page picture of `width` × `height` points: the screen's scale
    /// when it fits, smaller for very long pages so the picture stays a reasonable size.
    public static func renderScale(width: Double, height: Double, preferred: Double) -> Double {
        guard width > 0, height > 0 else { return preferred }
        let bySide = maxPixelSide / max(width, height)
        let byArea = (maxPixels / (width * height)).squareRoot()
        return max(0.1, min(preferred, bySide, byArea))
    }
}

/// Finds an element's box in the page, by CSS selector or under a point. WebEngine runs
/// `script` in the agents' isolated script world, with `input` as its one argument.
public enum ScreenshotElement {
    /// What the script answered, in CSS pixels of the viewport.
    public struct Box: Hashable, Sendable {
        public var rect: ScreenshotRect
        /// The page's `innerWidth`, to turn CSS pixels into points of the web view.
        public var viewportWidth: Double
    }

    private struct Input: Encodable {
        var selector: String?
        var x: Double?
        var y: Double?
        var viewWidth: Double?
    }

    /// The script's input for an element found by CSS selector.
    public static func input(selector: String) -> String { encode(Input(selector: selector)) }

    /// The script's input for the element under a point, in points of a web view `viewWidth` wide.
    public static func input(x: Double, y: Double, viewWidth: Double) -> String {
        encode(Input(x: x, y: y, viewWidth: viewWidth))
    }

    private static func encode(_ input: Input) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: (try? encoder.encode(input)) ?? Data("{}".utf8), as: UTF8.self)
    }

    private struct Answer: Decodable {
        var ok: Bool
        var error: String?
        var x: Double?
        var y: Double?
        var width: Double?
        var height: Double?
        var viewportWidth: Double?
    }

    /// Reads what the script answered.
    public static func box(from raw: String) throws -> Box {
        guard let answer = try? JSONDecoder().decode(Answer.self, from: Data(raw.utf8)) else {
            throw CommandError.unavailable("The page didn't answer. It may still be loading; try again.")
        }
        guard answer.ok, let x = answer.x, let y = answer.y, let width = answer.width, let height = answer.height else {
            throw CommandError.unavailable(answer.error ?? "The page refused.")
        }
        guard width > 0, height > 0 else { throw CommandError.unavailable("That element has no size on screen.") }
        return Box(rect: ScreenshotRect(x: x, y: y, width: width, height: height), viewportWidth: answer.viewportWidth ?? 0)
    }

    /// The body of an async function with one argument, `input` (JSON from `input(...)`).
    /// It answers `{"ok":true,"x":…,"y":…,"width":…,"height":…,"viewportWidth":…}` or `{"ok":false,"error":"…"}`.
    public static let script = #"""
    const q = JSON.parse(input);
    const fail = (error) => JSON.stringify({ ok: false, error });
    let el = null;
    if (q.selector) {
      try { el = document.querySelector(q.selector); } catch (e) { return fail("That isn't a valid CSS selector."); }
      if (!el) return fail("Nothing on the page matches that selector.");
      const r = el.getBoundingClientRect();
      if (r.top < 0 || r.left < 0 || r.bottom > innerHeight || r.right > innerWidth) {
        el.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "instant" });
      }
    } else {
      const scale = q.viewWidth > 0 && innerWidth > 0 ? q.viewWidth / innerWidth : 1;
      el = document.elementFromPoint(q.x / scale, q.y / scale);
      if (!el) return fail("Nothing is there.");
    }
    const box = el.getBoundingClientRect();
    return JSON.stringify({ ok: true, x: box.left, y: box.top, width: box.width, height: box.height, viewportWidth: innerWidth });
    """#
}
