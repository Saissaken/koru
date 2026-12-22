import Foundation

/// Converted lists made ready to compile, in one go off the main thread: the blocking rules cut
/// into lists and encoded once, and every exception gathered. A change to the allowed sites then
/// only encodes the short tail.
public struct PreparedRuleLists: Sendable {
    /// Blocking rules in all lists.
    public let ruleCount: Int
    /// Each list's blocking rules, kept to try a list WebKit refuses again in halves.
    public let chunks: [[ContentBlockerRule]]
    /// `chunks`, each encoded.
    public let encodedChunks: [String]
    /// Every list's exceptions, in order. They go in each list's tail.
    public let exceptions: [ContentBlockerRule]

    public init(_ outputs: [FilterListConverter.Output], size: Int = ContentBlockerJSON.maxBlockingRules) {
        let blocking = outputs.flatMap(\.blocking)
        ruleCount = blocking.count
        chunks = ContentBlockerJSON.chunks(blocking, size: size)
        encodedChunks = chunks.map { ContentBlockerJSON.encode($0) }
        exceptions = outputs.flatMap(\.exceptions)
    }

    /// Each list's JSON: its blocking rules, then `tail`.
    public func lists(tail: [ContentBlockerRule]) -> [String] {
        let encodedTail = ContentBlockerJSON.encode(tail)
        return encodedChunks.map { ContentBlockerJSON.joined([$0, encodedTail]) }
    }
}
