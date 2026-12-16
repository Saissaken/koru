import Foundation
import Testing

// A small fuzzing harness for the parsers that read untrusted input. Deterministic: every case
// comes from a seed, and a broken invariant prints how to run that case again.
//
//   swift test --filter Fuzz                                   300 cases per parser
//   FUZZ_ITERATIONS=100000 swift test --filter Fuzz            a long run
//   FUZZ_SEED=12345 FUZZ_ITERATIONS=100000 swift test --filter Fuzz    other inputs

/// Every fuzz suite, one test at a time: a crash then names the parser that caused it.
@Suite(.serialized) enum FuzzTests {}

/// SplitMix64: tiny, and the same numbers on every platform and Swift version.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// What one case found wrong. Checks add problems; the runner reports them with the input.
final class FuzzCheck {
    private(set) var problems: [String] = []

    func require(_ condition: Bool, _ problem: @autoclosure () -> String) {
        if !condition { problems.append(problem()) }
    }
}

enum Fuzz {
    /// Cases per parser: `FUZZ_ITERATIONS`, or a few hundred so CI stays fast.
    static let iterations: Int = ProcessInfo.processInfo.environment["FUZZ_ITERATIONS"].flatMap { Int($0) }.map { max(0, $0) } ?? 300
    /// `FUZZ_SEED` picks other inputs. The default is fixed, so CI runs the same cases every time.
    static let seed: UInt64 = ProcessInfo.processInfo.environment["FUZZ_SEED"].flatMap { UInt64($0) } ?? 0x6B6F_7275

    #if canImport(Darwin)
    static let isDarwin = true
    #else
    static let isDarwin = false
    #endif

    /// Checks every corpus entry, then `iterations` generated inputs. Stops at the first case
    /// that breaks an invariant and reports it with the seed that makes it again.
    static func run<Input>(
        _ name: String,
        corpus: [Input] = [],
        iterations: Int = Fuzz.iterations,
        sourceLocation: SourceLocation = #_sourceLocation,
        generate: (inout FuzzGen) -> Input,
        check: (Input, FuzzCheck) -> Void
    ) {
        for (index, input) in corpus.enumerated() {
            let found = FuzzCheck()
            check(input, found)
            if report(found, "\(name), corpus entry \(index)", input, sourceLocation) { return }
        }
        let nameSeed = name.utf8.reduce(UInt64(0xCBF2_9CE4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }
        for index in 0..<iterations {
            var gen = FuzzGen(seed: (seed ^ nameSeed) &+ UInt64(index) &* 0xD6E8_FEB8_6659_FD93)
            let input = generate(&gen)
            let found = FuzzCheck()
            check(input, found)
            let again = "\(name), case \(index): run again with FUZZ_SEED=\(seed) FUZZ_ITERATIONS=\(index + 1)"
            if report(found, again, input, sourceLocation) { return }
        }
    }

    private static func report<Input>(_ found: FuzzCheck, _ label: String, _ input: Input, _ location: SourceLocation) -> Bool {
        guard !found.problems.isEmpty else { return false }
        let shown: String
        if let data = input as? Data {
            shown = "\(data.count) bytes " + String(reflecting: String(decoding: data.prefix(500), as: UTF8.self))
        } else {
            shown = String(String(reflecting: input).prefix(800))
        }
        let problems = found.problems.prefix(5).joined(separator: "; ")
        Issue.record("\(label). \(problems). Input: \(shown)", sourceLocation: location)
        return true
    }
}

/// Makes inputs from a seed: random choices, hostile fragments, JSON and byte mutations.
struct FuzzGen {
    private var rng: SplitMix64

    init(seed: UInt64) { rng = SplitMix64(seed: seed) }

    mutating func below(_ bound: Int) -> Int { bound <= 1 ? 0 : Int(rng.next() % UInt64(bound)) }
    mutating func int(_ range: ClosedRange<Int>) -> Int { range.lowerBound + below(range.upperBound - range.lowerBound + 1) }
    mutating func chance(_ percent: Int) -> Bool { below(100) < percent }
    mutating func pick<T>(_ items: [T]) -> T { items[below(items.count)] }
    mutating func byte() -> UInt8 { UInt8(truncatingIfNeeded: rng.next()) }

    mutating func bytes(_ count: Int) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(count)
        for _ in 0..<count { out.append(byte()) }
        return out
    }

    /// Any scalar from ranges that tend to break things: ASCII, combining marks, bidi and
    /// zero-width controls, variation selectors, tags, emoji, and characters that join with what follows.
    mutating func scalar() -> Unicode.Scalar {
        let ranges: [ClosedRange<UInt32>] = [
            0...0x7F, 0x80...0x24F, 0x0300...0x036F, 0x0600...0x0605, 0x2000...0x206F, 0xFE00...0xFE0F,
            0xFEFF...0xFEFF, 0xFFF0...0xFFFD, 0x1F300...0x1F64F, 0xE0000...0xE007F, 0x10FFFD...0x10FFFD,
        ]
        let range = pick(ranges)
        let offset = UInt32(below(Int(range.upperBound - range.lowerBound) + 1))
        return Unicode.Scalar(range.lowerBound + offset) ?? "?"
    }

    mutating func word() -> String {
        var out = ""
        for _ in 0..<int(1...8) { out.append(pick(FuzzCorpus.wordCharacters)) }
        return out
    }

    /// Text made of words, hostile fragments, odd scalars, long runs and broken UTF-8.
    mutating func text(parts: ClosedRange<Int> = 0...8) -> String {
        var out = ""
        for _ in 0..<int(parts) {
            switch below(8) {
            case 0, 1: out += word()
            case 2: out += pick(FuzzCorpus.fragments)
            case 3: out.unicodeScalars.append(scalar())
            case 4: out += pick(FuzzCorpus.strings)
            case 5: out += pick([" ", "\n", "\r\n", "\t", "  "])
            case 6:
                let run = pick(["a", "/", ".", "%", "<", "\u{202E}", "(", "[", "\\", "0"])
                out += String(repeating: run, count: pick([2, 17, 300, 2_000]))
            default:
                let broken = pick(FuzzCorpus.invalidUTF8)
                out += String(decoding: broken, as: UTF8.self)
            }
        }
        return out
    }

    /// One of a few hosts, a dotted name made of hostile labels, or noise.
    mutating func host() -> String {
        if chance(10) { return text(parts: 1...2) }
        if chance(30) { return pick(FuzzCorpus.hosts) }
        var labels: [String] = []
        for _ in 0..<int(1...5) { labels.append(chance(70) ? pick(FuzzCorpus.labels) : word()) }
        return labels.joined(separator: chance(90) ? "." : pick(["..", ":", "@", "%2e"]))
    }

    /// `scheme://host:port/path?query#fragment`, every part optional and possibly hostile.
    mutating func urlString(schemes: [String] = FuzzCorpus.schemes) -> String {
        var out = pick(schemes)
        if chance(10) { out += word() + (chance(50) ? ":" + word() : "") + "@" }
        out += host()
        if chance(20) { out += ":" + pick(["80", "443", "8080", "0", "65536", "-1", "", "x"]) }
        if chance(70) { out += "/" + pick(FuzzCorpus.pathPieces) + (chance(30) ? "/" + word() : "") }
        if chance(50) { out += "?" + query() }
        if chance(20) { out += "#" + pick(FuzzCorpus.pathPieces) }
        return out
    }

    /// `name=value&...`, with tracking names in odd spellings among ordinary ones.
    mutating func query() -> String {
        var items: [String] = []
        for _ in 0..<int(0...5) {
            let name = chance(50) ? pick(FuzzCorpus.queryNames) : word()
            let value = chance(70) ? pick(FuzzCorpus.queryValues) : word()
            items.append(chance(15) ? name : name + "=" + value)
        }
        return items.joined(separator: chance(90) ? "&" : pick(["&&", ";", "&=", "#"]))
    }

    // MARK: JSON

    /// A JSON value as text: hostile numbers, escapes, deep nesting, sometimes broken.
    mutating func json(depth: Int = 0) -> String {
        if depth >= 5 || chance(35) { return jsonScalar() }
        if chance(5) { return FuzzGen.nested(int(1...520), object: chance(50)) }
        var items: [String] = []
        let isObject = chance(50)
        for _ in 0..<int(0...4) {
            let value = json(depth: depth + 1)
            items.append(isObject ? FuzzGen.quoted(pick(FuzzCorpus.jsonKeys)) + ":" + value : value)
        }
        let joined = items.joined(separator: ",")
        let text = isObject ? "{" + joined + "}" : "[" + joined + "]"
        return chance(3) ? String(text.dropLast()) : text
    }

    mutating func jsonScalar() -> String {
        switch below(6) {
        case 0: return pick(FuzzCorpus.numbers)
        case 1: return pick(["true", "false", "null", "\"\"", "\"\\ud800\"", "\"\\u0000\"", "\"\\udfff\\ud800\""])
        case 2: return String(int(-3...300))
        default: return FuzzGen.quoted(text(parts: 0...3))
        }
    }

    /// A JSON string literal for any text.
    static func quoted(_ text: String) -> String {
        var out = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            default:
                if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) } else { out.unicodeScalars.append(scalar) }
            }
        }
        return out + "\""
    }

    /// `[[[...]]]` or `{"a":{"a":...}}`, `depth` levels deep.
    static func nested(_ depth: Int, object: Bool) -> String {
        object
            ? String(repeating: "{\"a\":", count: depth) + "1" + String(repeating: "}", count: depth)
            : String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
    }

    // MARK: Mutations

    /// The bytes with a few random changes: bit flips, insertions, deletions, cuts, repeats,
    /// hostile fragments and invalid UTF-8.
    mutating func mutate(_ input: [UInt8]) -> [UInt8] {
        var out = input
        for _ in 0..<int(1...4) {
            let at = below(out.count + 1)
            switch below(7) {
            case 0 where !out.isEmpty:
                out[min(at, out.count - 1)] ^= UInt8(1 << below(8))
            case 1:
                out.insert(contentsOf: bytes(int(1...4)), at: at)
            case 2:
                out.removeSubrange(at..<min(out.count, at + int(1...16)))
            case 3:
                out.insert(contentsOf: Array(pick(FuzzCorpus.fragments).utf8), at: at)
            case 4:
                out = Array(out.prefix(at))
            case 5:
                let chunk = Array(out[at..<min(out.count, at + int(1...32))])
                out.insert(contentsOf: chunk, at: below(out.count + 1))
            default:
                out.insert(contentsOf: pick(FuzzCorpus.invalidUTF8), at: at)
            }
        }
        return out
    }

    mutating func mutate(_ text: String) -> String {
        String(decoding: mutate(Array(text.utf8)), as: UTF8.self)
    }
}
