import Foundation

/// The two ways Koru writes JSON. Keys are sorted, so the same value always gives the same text,
/// and "/" is written as is.
public enum JSONCoding {
    /// One line: for scripts, rule lists and messages.
    public static func compact(isoDates: Bool = false) -> JSONEncoder {
        encoder([.sortedKeys, .withoutEscapingSlashes], isoDates: isoDates)
    }

    /// Indented: for files people may open, and for command answers.
    public static func pretty(isoDates: Bool = false) -> JSONEncoder {
        encoder([.prettyPrinted, .sortedKeys, .withoutEscapingSlashes], isoDates: isoDates)
    }

    /// `value` as one line of JSON text, or `fallback` when it can't be encoded.
    public static func string(_ value: some Encodable, or fallback: String) -> String {
        (try? compact().encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? fallback
    }

    private static func encoder(_ formatting: JSONEncoder.OutputFormatting, isoDates: Bool) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = formatting
        if isoDates { encoder.dateEncodingStrategy = .iso8601 }
        return encoder
    }
}
