import Foundation

// MARK: - CRC-32

enum CRC32 {
    static let table: [UInt32] = {
        var table = [UInt32](repeating: 0, count: 256)
        for n in 0..<256 {
            var c = UInt32(n)
            for _ in 0..<8 {
                if c & 1 != 0 {
                    c = 0xEDB8_8320 ^ (c >> 1)
                } else {
                    c = c >> 1
                }
            }
            table[n] = c
        }
        return table
    }()

    static func checksum(_ bytes: [UInt8]) -> UInt32 {
        let table = Self.table
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            let index = Int((crc ^ UInt32(byte)) & 0xff)
            crc = table[index] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}

// MARK: - DEFLATE

/// A canonical Huffman code as counts per length and symbols in code order (as in zlib's puff.c).
private struct HuffmanCode {
    var counts: [Int]
    var symbols: [Int]
    /// More codes than the lengths allow: not a valid code.
    var isOversubscribed: Bool

    init(lengths: [Int]) {
        var counts = [Int](repeating: 0, count: 16)
        for length in lengths {
            counts[length] += 1
        }
        var left = 1
        var oversubscribed = false
        for length in 1...15 {
            left <<= 1
            left -= counts[length]
            if left < 0 { oversubscribed = true }
        }
        var offsets = [Int](repeating: 0, count: 16)
        for length in 1..<15 {
            offsets[length + 1] = offsets[length] + counts[length]
        }
        var symbols = [Int](repeating: 0, count: lengths.count)
        if !oversubscribed {
            for (symbol, length) in lengths.enumerated() where length != 0 {
                symbols[offsets[length]] = symbol
                offsets[length] += 1
            }
        }
        self.counts = counts
        self.symbols = symbols
        self.isOversubscribed = oversubscribed
    }
}

/// A raw DEFLATE (RFC 1951) decoder that throws on any invalid input and never writes more than `limit` bytes.
struct Inflater {
    private static let lengthBase: [Int] = [
        3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258,
    ]
    private static let lengthExtra: [Int] = [
        0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0,
    ]
    private static let distanceBase: [Int] = [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073,
        4097, 6145, 8193, 12289, 16385, 24577,
    ]
    private static let distanceExtra: [Int] = [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13,
    ]
    private static let codeLengthOrder: [Int] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    private static let fixedLiteralCode: HuffmanCode = {
        var lengths = [Int](repeating: 8, count: 288)
        for i in 144..<256 { lengths[i] = 9 }
        for i in 256..<280 { lengths[i] = 7 }
        return HuffmanCode(lengths: lengths)
    }()
    private static let fixedDistanceCode = HuffmanCode(lengths: [Int](repeating: 5, count: 30))

    private let input: [UInt8]
    private var position: Int
    private let end: Int
    private var bitBuffer: UInt64 = 0
    private var bitCount: Int = 0
    private var output: [UInt8] = []
    private let limit: Int

    /// Inflates `input[start..<end]`, failing if the result would be longer than `limit`.
    static func inflate(_ input: [UInt8], from start: Int, to end: Int, limit: Int) throws -> [UInt8] {
        var inflater = Inflater(input: input, start: start, end: end, limit: limit)
        try inflater.run()
        return inflater.output
    }

    private init(input: [UInt8], start: Int, end: Int, limit: Int) {
        self.input = input
        self.position = start
        self.end = end
        self.limit = limit
        output.reserveCapacity(min(limit, 16 * 1024 * 1024))
    }

    private static func damaged() -> ExtensionPackageError {
        .malformed("compressed data is invalid")
    }

    private mutating func refill() {
        while bitCount <= 48 && position < end {
            bitBuffer |= UInt64(input[position]) << UInt64(bitCount)
            position += 1
            bitCount += 8
        }
    }

    /// The next `count` bits (0 to 16), least significant first.
    private mutating func bits(_ count: Int) throws -> Int {
        if count == 0 { return 0 }
        if bitCount < count {
            refill()
            guard bitCount >= count else { throw Self.damaged() }
        }
        let mask = (UInt64(1) << UInt64(count)) &- 1
        let value = Int(bitBuffer & mask)
        bitBuffer >>= UInt64(count)
        bitCount -= count
        return value
    }

    private mutating func decode(_ code: HuffmanCode) throws -> Int {
        if bitCount < 15 { refill() }
        var buffer = bitBuffer
        var value = 0
        var first = 0
        var index = 0
        var length = 1
        while length <= 15 {
            guard length <= bitCount else { throw Self.damaged() }
            value |= Int(buffer & 1)
            buffer >>= 1
            let count = code.counts[length]
            if value < first + count {
                bitBuffer = buffer
                bitCount -= length
                let symbolIndex = index + (value - first)
                guard symbolIndex >= 0 && symbolIndex < code.symbols.count else { throw Self.damaged() }
                return code.symbols[symbolIndex]
            }
            index += count
            first += count
            first <<= 1
            value <<= 1
            length += 1
        }
        throw Self.damaged()
    }

    private mutating func run() throws {
        var isLast = false
        while !isLast {
            let lastBit = try bits(1)
            isLast = lastBit == 1
            let type = try bits(2)
            switch type {
            case 0: try storedBlock()
            case 1: try codes(literal: Self.fixedLiteralCode, distance: Self.fixedDistanceCode)
            case 2: try dynamicBlock()
            default: throw Self.damaged()
            }
        }
    }

    private mutating func storedBlock() throws {
        // Drop to a byte boundary, then hand the whole bytes still in the buffer back to the input.
        let extra = bitCount % 8
        bitBuffer >>= UInt64(extra)
        bitCount -= extra
        position -= bitCount / 8
        bitBuffer = 0
        bitCount = 0

        guard end - position >= 4 else { throw Self.damaged() }
        let length = LittleEndian.u16(input, position)
        let complement = LittleEndian.u16(input, position + 2)
        position += 4
        guard length == (~complement & 0xffff) else { throw Self.damaged() }
        guard end - position >= length else { throw Self.damaged() }
        guard limit - output.count >= length else { throw Self.damaged() }
        output.append(contentsOf: input[position..<(position + length)])
        position += length
    }

    private mutating func dynamicBlock() throws {
        let literalCount = try bits(5) + 257
        let distanceCount = try bits(5) + 1
        let codeLengthCount = try bits(4) + 4
        guard literalCount <= 286 && distanceCount <= 30 else { throw Self.damaged() }

        var codeLengthLengths = [Int](repeating: 0, count: 19)
        for i in 0..<codeLengthCount {
            codeLengthLengths[Self.codeLengthOrder[i]] = try bits(3)
        }
        let codeLengthCode = HuffmanCode(lengths: codeLengthLengths)
        guard !codeLengthCode.isOversubscribed else { throw Self.damaged() }

        let total = literalCount + distanceCount
        var lengths = [Int](repeating: 0, count: total)
        var index = 0
        while index < total {
            let symbol = try decode(codeLengthCode)
            if symbol < 16 {
                lengths[index] = symbol
                index += 1
                continue
            }
            var repeated = 0
            var times = 0
            switch symbol {
            case 16:
                guard index > 0 else { throw Self.damaged() }
                repeated = lengths[index - 1]
                times = try 3 + bits(2)
            case 17:
                times = try 3 + bits(3)
            case 18:
                times = try 11 + bits(7)
            default:
                throw Self.damaged()
            }
            guard index + times <= total else { throw Self.damaged() }
            for _ in 0..<times {
                lengths[index] = repeated
                index += 1
            }
        }
        guard lengths[256] != 0 else { throw Self.damaged() }

        let literalCode = HuffmanCode(lengths: Array(lengths[0..<literalCount]))
        let distanceCode = HuffmanCode(lengths: Array(lengths[literalCount..<total]))
        guard !literalCode.isOversubscribed && !distanceCode.isOversubscribed else { throw Self.damaged() }
        try codes(literal: literalCode, distance: distanceCode)
    }

    private mutating func codes(literal: HuffmanCode, distance: HuffmanCode) throws {
        while true {
            let symbol = try decode(literal)
            if symbol < 256 {
                guard output.count < limit else { throw Self.damaged() }
                output.append(UInt8(truncatingIfNeeded: symbol))
            } else if symbol == 256 {
                return
            } else {
                let lengthSymbol = symbol - 257
                guard lengthSymbol < Self.lengthBase.count else { throw Self.damaged() }
                let length = try Self.lengthBase[lengthSymbol] + bits(Self.lengthExtra[lengthSymbol])
                let distanceSymbol = try decode(distance)
                guard distanceSymbol < Self.distanceBase.count else { throw Self.damaged() }
                let back = try Self.distanceBase[distanceSymbol] + bits(Self.distanceExtra[distanceSymbol])
                guard back <= output.count else { throw Self.damaged() }
                guard limit - output.count >= length else { throw Self.damaged() }
                let start = output.count - back
                for i in 0..<length {
                    output.append(output[start + i])
                }
            }
        }
    }
}
