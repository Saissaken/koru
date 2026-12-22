import Foundation

/// An array decoded one element at a time: an element that can't be read (a field this version
/// doesn't know, a damaged entry) is skipped, so one bad entry never loses the rest of a saved file.
public struct LossyArray<Element: Decodable>: Decodable {
    public let elements: [Element]
    /// How many entries were skipped.
    public let skipped: Int

    public init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var elements: [Element] = []
        var skipped = 0
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else {
                // A failed decode doesn't move past the entry; reading it as anything does.
                _ = try container.decode(Skipped.self)
                skipped += 1
            }
        }
        self.elements = elements
        self.skipped = skipped
    }

    private struct Skipped: Decodable {
        init(from decoder: Decoder) throws {}
    }
}
