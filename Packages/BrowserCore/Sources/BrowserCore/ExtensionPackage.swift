import Foundation

// Extension packages without the Mac: Chrome's .crx files and plain zips are read here, so the
// checks that keep a bad package from being unpacked are tested on Linux. Nothing is written to
// disk until the whole archive has been read and every name has been checked. Signatures are
// not verified here: that needs the Mac's Security framework, so the Extensions feature does it
// with what CRXPackage says each signature covers.

/// Why a package can't be read or installed.
public enum ExtensionPackageError: Error, Equatable, CustomStringConvertible {
    /// Neither a zip nor a CRX.
    case notAPackage
    /// Chrome's old format, no longer installable.
    case crx2
    case malformed(String)
    /// Zip64, encryption, or a compression method other than stored or deflate.
    case unsupported(String)
    /// An absolute path, "..", a backslash, an empty component or a NUL.
    case unsafePath(String)
    case tooLarge
    case checksumMismatch(String)

    public var description: String {
        switch self {
        case .notAPackage:
            return "The file is not an extension package."
        case .crx2:
            return "The extension uses Chrome's old package format, which can no longer be installed."
        case .malformed(let detail):
            return "The extension package is damaged: \(detail)."
        case .unsupported(let detail):
            return "The extension package uses something Koru can't read: \(detail)."
        case .unsafePath(let path):
            return "The extension package contains an unsafe file name: \(path)."
        case .tooLarge:
            return "The extension package is too large."
        case .checksumMismatch(let path):
            return "A file in the extension package is damaged: \(path)."
        }
    }
}

// MARK: - SHA-256

/// SHA-256, pure Swift.
public enum SHA256Digest {
    private static let roundConstants: [UInt32] = [
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
        0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
        0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
        0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
        0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
        0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
        0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
        0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ]

    public static func hash(_ data: Data) -> [UInt8] {
        hash([UInt8](data))
    }

    public static func hash(_ bytes: [UInt8]) -> [UInt8] {
        var state: [UInt32] = [
            0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
        ]
        // Padding: a 1 bit, zeros up to 56 bytes into the last block, then the length in bits.
        var message = bytes
        let bitLength = UInt64(bytes.count) &* 8
        message.append(0x80)
        while message.count % 64 != 56 {
            message.append(0)
        }
        var shift = 56
        while shift >= 0 {
            message.append(UInt8(truncatingIfNeeded: bitLength >> UInt64(shift)))
            shift -= 8
        }

        var w = [UInt32](repeating: 0, count: 64)
        var blockStart = 0
        while blockStart < message.count {
            for i in 0..<16 {
                let j = blockStart + i * 4
                let b0 = UInt32(message[j]) << 24
                let b1 = UInt32(message[j + 1]) << 16
                let b2 = UInt32(message[j + 2]) << 8
                let b3 = UInt32(message[j + 3])
                w[i] = b0 | b1 | b2 | b3
            }
            for i in 16..<64 {
                let x = w[i - 15]
                let y = w[i - 2]
                let s0 = rotateRight(x, 7) ^ rotateRight(x, 18) ^ (x >> 3)
                let s1 = rotateRight(y, 17) ^ rotateRight(y, 19) ^ (y >> 10)
                w[i] = w[i - 16] &+ s0 &+ w[i - 7] &+ s1
            }

            var a = state[0]
            var b = state[1]
            var c = state[2]
            var d = state[3]
            var e = state[4]
            var f = state[5]
            var g = state[6]
            var h = state[7]
            for i in 0..<64 {
                let sum1 = rotateRight(e, 6) ^ rotateRight(e, 11) ^ rotateRight(e, 25)
                let choice = (e & f) ^ (~e & g)
                let temp1 = h &+ sum1 &+ choice &+ roundConstants[i] &+ w[i]
                let sum0 = rotateRight(a, 2) ^ rotateRight(a, 13) ^ rotateRight(a, 22)
                let majority = (a & b) ^ (a & c) ^ (b & c)
                let temp2 = sum0 &+ majority
                h = g
                g = f
                f = e
                e = d &+ temp1
                d = c
                c = b
                b = a
                a = temp1 &+ temp2
            }
            state[0] = state[0] &+ a
            state[1] = state[1] &+ b
            state[2] = state[2] &+ c
            state[3] = state[3] &+ d
            state[4] = state[4] &+ e
            state[5] = state[5] &+ f
            state[6] = state[6] &+ g
            state[7] = state[7] &+ h
            blockStart += 64
        }

        var digest: [UInt8] = []
        digest.reserveCapacity(32)
        for word in state {
            digest.append(UInt8(truncatingIfNeeded: word >> 24))
            digest.append(UInt8(truncatingIfNeeded: word >> 16))
            digest.append(UInt8(truncatingIfNeeded: word >> 8))
            digest.append(UInt8(truncatingIfNeeded: word))
        }
        return digest
    }

    private static func rotateRight(_ value: UInt32, _ count: UInt32) -> UInt32 {
        (value >> count) | (value << (32 - count))
    }
}

// MARK: - Extension ids

/// Chrome extension ids: 32 letters a–p.
public enum ExtensionID {
    /// Each hex digit of the first 16 bytes becomes a letter from a (0) to p (15).
    public static func from(hash: [UInt8]) -> String {
        var scalars = String.UnicodeScalarView()
        for byte in hash.prefix(16) {
            scalars.append(Unicode.Scalar(UInt8(97) + (byte >> 4)))
            scalars.append(Unicode.Scalar(UInt8(97) + (byte & 0x0f)))
        }
        return String(scalars)
    }

    /// The id Chrome gives a public key (DER SubjectPublicKeyInfo): from(hash: SHA-256 of it).
    public static func from(publicKey: Data) -> String {
        from(hash: SHA256Digest.hash(publicKey))
    }

    /// A new random id, for extensions with no key.
    public static func random() -> String {
        var bytes: [UInt8] = []
        for _ in 0..<16 {
            bytes.append(UInt8.random(in: 0...255))
        }
        return from(hash: bytes)
    }

    public static func isValid(_ id: String) -> Bool {
        let utf8 = Array(id.utf8)
        guard utf8.count == 32 else { return false }
        return utf8.allSatisfy { $0 >= 97 && $0 <= 112 }
    }
}

// MARK: - Little-endian helpers

/// Reads little-endian integers from bytes whose bounds the caller has checked.
private enum LittleEndian {
    static func u16(_ bytes: [UInt8], _ offset: Int) -> Int {
        let low = Int(bytes[offset])
        let high = Int(bytes[offset + 1])
        return low | (high << 8)
    }

    static func u32(_ bytes: [UInt8], _ offset: Int) -> Int {
        let b0 = Int(bytes[offset])
        let b1 = Int(bytes[offset + 1]) << 8
        let b2 = Int(bytes[offset + 2]) << 16
        let b3 = Int(bytes[offset + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    static func bytes(ofUInt32 value: Int) -> [UInt8] {
        let v = UInt32(truncatingIfNeeded: value)
        return [
            UInt8(truncatingIfNeeded: v),
            UInt8(truncatingIfNeeded: v >> 8),
            UInt8(truncatingIfNeeded: v >> 16),
            UInt8(truncatingIfNeeded: v >> 24),
        ]
    }
}

// MARK: - Protocol buffers

/// Just enough of the protobuf wire format for a CRX header: varints and length-delimited fields.
private struct ProtobufReader {
    enum Value {
        case varint(UInt64)
        case bytes([UInt8])
    }

    let bytes: [UInt8]
    var position: Int
    let end: Int

    init(_ bytes: [UInt8], from start: Int, to end: Int) {
        self.bytes = bytes
        self.position = start
        self.end = end
    }

    init(_ bytes: [UInt8]) {
        self.init(bytes, from: 0, to: bytes.count)
    }

    var isAtEnd: Bool { position >= end }

    mutating func readVarint() throws -> UInt64 {
        var result: UInt64 = 0
        var shift: UInt64 = 0
        while true {
            guard position < end else { throw ExtensionPackageError.malformed("the package header ends too soon") }
            guard shift < 64 else { throw ExtensionPackageError.malformed("the package header has a number that is too long") }
            let byte = bytes[position]
            position += 1
            result |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return result }
            shift += 7
        }
    }

    /// The next field's number and value.
    mutating func readField() throws -> (number: UInt64, value: Value) {
        let key = try readVarint()
        let number = key >> 3
        let wireType = key & 7
        switch wireType {
        case 0:
            let value = try readVarint()
            return (number, .varint(value))
        case 2:
            let length = try readVarint()
            guard length <= UInt64(end - position) else {
                throw ExtensionPackageError.malformed("a field in the package header runs past its end")
            }
            let count = Int(length)
            let value = Array(bytes[position..<(position + count)])
            position += count
            return (number, .bytes(value))
        default:
            throw ExtensionPackageError.malformed("the package header has a field of an unknown kind")
        }
    }
}

// MARK: - CRX

/// A Chrome package (.crx, version 3): "Cr24", UInt32 LE version 3, UInt32 LE header length, a protobuf CrxFileHeader, then a zip.
/// Parsing doesn't verify signatures (that needs the Mac's Security framework); it says what each one covers.
public struct CRXPackage: Sendable {
    public struct Proof: Sendable, Equatable {
        public enum Algorithm: Sendable, Equatable { case rsaSHA256, ecdsaSHA256 }
        public var algorithm: Algorithm
        /// DER SubjectPublicKeyInfo, as in the header.
        public var publicKey: Data
        public var signature: Data
        /// SHA-256 of the key starts with the package's crx_id: the developer's key.
        public var isDeveloperKey: Bool
        /// The key is the Chrome Web Store's (its SHA-256 is webStoreKeyHash).
        public var isWebStoreKey: Bool
    }

    /// The extension id, from crx_id in the signed header data.
    public let id: String
    public let proofs: [Proof]
    /// What every signature covers: "CRX3 SignedData" + one 0 byte + UInt32 LE length of signed_header_data + signed_header_data + the zip bytes.
    public let signedMessage: Data
    /// The zip inside.
    public let archive: Data

    /// SHA-256 of the Chrome Web Store's signing key (Chrome's kPublisherKeyHash).
    public static let webStoreKeyHash: [UInt8] = [
        0x61, 0xf7, 0xf2, 0xa6, 0xbf, 0xcf, 0x74, 0xcd, 0x0b, 0xc1, 0xfe, 0x24, 0x97, 0xcc, 0x9b, 0x04,
        0x25, 0x4c, 0x65, 0x8f, 0x79, 0xf2, 0x14, 0x53, 0x92, 0x86, 0x7e, 0xa8, 0x36, 0x63, 0x67, 0xcf,
    ]

    private static let magic: [UInt8] = [0x43, 0x72, 0x32, 0x34]  // "Cr24"
    private static let maxHeaderLength = 1024 * 1024

    /// Whether the data starts with "Cr24".
    public static func isCRX(_ data: Data) -> Bool {
        Array(data.prefix(4)) == magic
    }

    public init(_ data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count >= 4, Array(bytes[0..<4]) == Self.magic else { throw ExtensionPackageError.notAPackage }
        guard bytes.count >= 12 else { throw ExtensionPackageError.malformed("the package header is cut off") }
        let version = LittleEndian.u32(bytes, 4)
        if version == 2 { throw ExtensionPackageError.crx2 }
        guard version == 3 else { throw ExtensionPackageError.malformed("the package version \(version) is unknown") }
        let headerLength = LittleEndian.u32(bytes, 8)
        guard headerLength <= Self.maxHeaderLength else { throw ExtensionPackageError.malformed("the package header is too long") }
        let archiveStart = 12 + headerLength
        guard archiveStart <= bytes.count else { throw ExtensionPackageError.malformed("the package header is cut off") }

        // CrxFileHeader: 2 = RSA proofs, 3 = ECDSA proofs, 10000 = signed_header_data.
        var keyProofs: [(Proof.Algorithm, [UInt8], [UInt8])] = []
        var signedHeaderData: [UInt8]? = nil
        var header = ProtobufReader(bytes, from: 12, to: archiveStart)
        while !header.isAtEnd {
            let field = try header.readField()
            guard case .bytes(let value) = field.value else { continue }
            switch field.number {
            case 2, 3:
                let algorithm: Proof.Algorithm = field.number == 2 ? .rsaSHA256 : .ecdsaSHA256
                var publicKey: [UInt8] = []
                var signature: [UInt8] = []
                var proof = ProtobufReader(value)
                while !proof.isAtEnd {
                    let proofField = try proof.readField()
                    guard case .bytes(let proofValue) = proofField.value else { continue }
                    if proofField.number == 1 { publicKey = proofValue }
                    if proofField.number == 2 { signature = proofValue }
                }
                keyProofs.append((algorithm, publicKey, signature))
            case 10000:
                signedHeaderData = value
            default:
                continue
            }
        }
        guard let signedHeaderData else { throw ExtensionPackageError.malformed("the package has no signed header") }

        // SignedData: 1 = crx_id, 16 bytes.
        var crxID: [UInt8]? = nil
        var signed = ProtobufReader(signedHeaderData)
        while !signed.isAtEnd {
            let field = try signed.readField()
            if field.number == 1, case .bytes(let value) = field.value { crxID = value }
        }
        guard let crxID, crxID.count == 16 else { throw ExtensionPackageError.malformed("the package has no extension id") }

        let archiveBytes = Array(bytes[archiveStart..<bytes.count])
        var message: [UInt8] = Array("CRX3 SignedData".utf8)
        message.append(0)
        message.append(contentsOf: LittleEndian.bytes(ofUInt32: signedHeaderData.count))
        message.append(contentsOf: signedHeaderData)
        message.append(contentsOf: archiveBytes)

        var proofs: [Proof] = []
        for (algorithm, publicKey, signature) in keyProofs {
            let keyHash = SHA256Digest.hash(publicKey)
            proofs.append(Proof(
                algorithm: algorithm,
                publicKey: Data(publicKey),
                signature: Data(signature),
                isDeveloperKey: Array(keyHash.prefix(16)) == crxID,
                isWebStoreKey: keyHash == Self.webStoreKeyHash
            ))
        }

        self.id = ExtensionID.from(hash: crxID)
        self.proofs = proofs
        self.signedMessage = Data(message)
        self.archive = Data(archiveBytes)
    }
}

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

// MARK: - Zip

/// A zip archive read from memory, checked before anything is unpacked.
public struct ZipArchive: Sendable {
    public struct Entry: Sendable, Equatable {
        /// As stored, "/"-separated, without a trailing "/" for folders.
        public var path: String
        public var isDirectory: Bool
        /// Uncompressed.
        public var size: Int
        var method: Int
        var compressedSize: Int
        var crc: UInt32
        var localHeaderOffset: Int
    }

    public let entries: [Entry]
    private let bytes: [UInt8]

    private static let maxEntries = 20000
    private static let endRecordSignature = 0x0605_4b50
    private static let zip64LocatorSignature = 0x0706_4b50
    private static let centralSignature = 0x0201_4b50
    private static let localSignature = 0x0403_4b50

    /// Reads the central directory and checks every entry; nothing is inflated yet.
    public init(_ data: Data, maxTotalSize: Int = 512 * 1024 * 1024) throws {
        let bytes = [UInt8](data)
        guard bytes.count >= 22 else { throw ExtensionPackageError.notAPackage }

        // The end-of-central-directory record is the last 22 bytes plus a comment of up to 65535.
        var endRecord = -1
        var candidate = bytes.count - 22
        let lowest = max(0, bytes.count - 65557)
        while candidate >= lowest {
            if LittleEndian.u32(bytes, candidate) == Self.endRecordSignature {
                let commentLength = LittleEndian.u16(bytes, candidate + 20)
                if candidate + 22 + commentLength <= bytes.count {
                    endRecord = candidate
                    break
                }
            }
            candidate -= 1
        }
        guard endRecord >= 0 else { throw ExtensionPackageError.notAPackage }

        let diskNumber = LittleEndian.u16(bytes, endRecord + 4)
        let directoryDisk = LittleEndian.u16(bytes, endRecord + 6)
        let entriesOnDisk = LittleEndian.u16(bytes, endRecord + 8)
        let entryCount = LittleEndian.u16(bytes, endRecord + 10)
        let directorySize = LittleEndian.u32(bytes, endRecord + 12)
        let directoryOffset = LittleEndian.u32(bytes, endRecord + 16)

        if endRecord >= 20 && LittleEndian.u32(bytes, endRecord - 20) == Self.zip64LocatorSignature {
            throw ExtensionPackageError.unsupported("zip64")
        }
        if entryCount == 0xffff || entriesOnDisk == 0xffff || directorySize == 0xffff_ffff || directoryOffset == 0xffff_ffff {
            throw ExtensionPackageError.unsupported("zip64")
        }
        guard diskNumber == 0 && directoryDisk == 0 && entriesOnDisk == entryCount else {
            throw ExtensionPackageError.unsupported("an archive split across disks")
        }
        guard entryCount <= Self.maxEntries else { throw ExtensionPackageError.tooLarge }
        guard directoryOffset <= endRecord && directorySize <= endRecord - directoryOffset else {
            throw ExtensionPackageError.malformed("the file list is outside the archive")
        }

        var entries: [Entry] = []
        entries.reserveCapacity(entryCount)
        var seenPaths = Set<String>()
        var totalSize = 0
        var offset = directoryOffset
        let directoryEnd = directoryOffset + directorySize
        for _ in 0..<entryCount {
            guard directoryEnd - offset >= 46, LittleEndian.u32(bytes, offset) == Self.centralSignature else {
                throw ExtensionPackageError.malformed("the file list is cut off")
            }
            let madeBy = LittleEndian.u16(bytes, offset + 4)
            let flags = LittleEndian.u16(bytes, offset + 8)
            let method = LittleEndian.u16(bytes, offset + 10)
            let crc = UInt32(truncatingIfNeeded: LittleEndian.u32(bytes, offset + 16))
            let compressedSize = LittleEndian.u32(bytes, offset + 20)
            let size = LittleEndian.u32(bytes, offset + 24)
            let nameLength = LittleEndian.u16(bytes, offset + 28)
            let extraLength = LittleEndian.u16(bytes, offset + 30)
            let commentLength = LittleEndian.u16(bytes, offset + 32)
            let externalAttributes = LittleEndian.u32(bytes, offset + 38)
            let localHeaderOffset = LittleEndian.u32(bytes, offset + 42)
            let recordLength = 46 + nameLength + extraLength + commentLength
            guard directoryEnd - offset >= recordLength else { throw ExtensionPackageError.malformed("the file list is cut off") }

            let nameBytes = Array(bytes[(offset + 46)..<(offset + 46 + nameLength)])
            guard let rawName = String(bytes: nameBytes, encoding: .utf8) else {
                throw ExtensionPackageError.malformed("a file name is not valid text")
            }
            offset += recordLength

            if compressedSize == 0xffff_ffff || size == 0xffff_ffff || localHeaderOffset == 0xffff_ffff {
                throw ExtensionPackageError.unsupported("zip64")
            }
            if flags & 1 != 0 { throw ExtensionPackageError.unsupported("encrypted files") }
            guard method == 0 || method == 8 else {
                throw ExtensionPackageError.unsupported("compression method \(method)")
            }
            if method == 0 && compressedSize != size {
                throw ExtensionPackageError.malformed("a stored file has two different sizes")
            }

            let (path, nameIsDirectory) = try Self.checkedPath(rawName, nameBytes: nameBytes)
            var isDirectory = nameIsDirectory
            if madeBy >> 8 == 3 {
                let fileType = (externalAttributes >> 16) & 0o170000
                switch fileType {
                case 0, 0o100000:
                    break
                case 0o040000:
                    isDirectory = true
                default:
                    throw ExtensionPackageError.unsupported("a link or special file (\(path))")
                }
            }
            if isDirectory && size != 0 {
                throw ExtensionPackageError.malformed("a folder has contents (\(path))")
            }
            guard seenPaths.insert(path.lowercased()).inserted else {
                throw ExtensionPackageError.malformed("two files are named \(path)")
            }
            totalSize += size
            guard totalSize <= maxTotalSize else { throw ExtensionPackageError.tooLarge }

            entries.append(Entry(
                path: path,
                isDirectory: isDirectory,
                size: size,
                method: method,
                compressedSize: compressedSize,
                crc: crc,
                localHeaderOffset: localHeaderOffset
            ))
        }
        self.entries = entries
        self.bytes = bytes
    }

    /// The name without its trailing "/", or unsafePath when it could reach outside the folder it's unpacked into.
    private static func checkedPath(_ name: String, nameBytes: [UInt8]) throws -> (String, Bool) {
        guard !nameBytes.contains(0) && !nameBytes.contains(0x5c) else {  // NUL, "\"
            throw ExtensionPackageError.unsafePath(name)
        }
        var path = name
        var isDirectory = false
        if path.hasSuffix("/") {
            isDirectory = true
            path.removeLast()
        }
        guard !path.isEmpty && !path.hasPrefix("/") else { throw ExtensionPackageError.unsafePath(name) }
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        for component in components {
            if component.isEmpty || component == "." || component == ".." {
                throw ExtensionPackageError.unsafePath(name)
            }
        }
        return (path, isDirectory)
    }

    /// One file's bytes, inflated, checked against its size and CRC-32.
    public func contents(of entry: Entry) throws -> Data {
        if entry.isDirectory { return Data() }
        let header = entry.localHeaderOffset
        guard header >= 0, bytes.count - header >= 30, LittleEndian.u32(bytes, header) == Self.localSignature else {
            throw ExtensionPackageError.malformed("the file \(entry.path) can't be found in the archive")
        }
        // The local name and extra field can differ in length from the central directory's.
        let nameLength = LittleEndian.u16(bytes, header + 26)
        let extraLength = LittleEndian.u16(bytes, header + 28)
        let start = header + 30 + nameLength + extraLength
        guard start <= bytes.count, bytes.count - start >= entry.compressedSize else {
            throw ExtensionPackageError.malformed("the file \(entry.path) is cut off")
        }
        let end = start + entry.compressedSize

        let result: [UInt8]
        if entry.method == 0 {
            result = Array(bytes[start..<end])
        } else {
            result = try Inflater.inflate(bytes, from: start, to: end, limit: entry.size)
        }
        guard result.count == entry.size else {
            throw ExtensionPackageError.malformed("the file \(entry.path) has the wrong size")
        }
        guard CRC32.checksum(result) == entry.crc else {
            throw ExtensionPackageError.checksumMismatch(entry.path)
        }
        return Data(result)
    }

    /// The folder every entry is inside, when there is exactly one and no file at the top level (a zip of a folder), e.g. "my-extension". nil otherwise.
    public var commonRoot: String? {
        var root: String? = nil
        // Finder's zips add a __MACOSX folder and .DS_Store files; they don't count.
        for entry in entries where !entry.path.hasPrefix("__MACOSX") && entry.path != ".DS_Store" {
            let components = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            guard let first = components.first else { return nil }
            if components.count == 1 && !entry.isDirectory { return nil }
            let name = String(first)
            if let root, root != name { return nil }
            root = name
        }
        return root
    }

    /// Writes every entry under `directory`, which must not exist yet (it is created), dropping `prefix` + "/" from each path when given
    /// (entries not under the prefix are skipped). Never follows or writes outside `directory`.
    public func extract(to directory: URL, droppingPrefix prefix: String? = nil) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: directory.path) {
            throw CocoaError(.fileWriteFileExists)
        }

        var trimmedPrefix: String? = nil
        if var prefix, !prefix.isEmpty {
            while prefix.hasSuffix("/") { prefix.removeLast() }
            if !prefix.isEmpty { trimmedPrefix = prefix }
        }

        // Inflate and check everything before the first byte is written.
        var planned: [(components: [String], isDirectory: Bool, contents: Data)] = []
        for entry in entries {
            var relative = entry.path
            if let trimmedPrefix {
                if relative == trimmedPrefix { continue }
                guard relative.hasPrefix(trimmedPrefix + "/") else { continue }
                relative = String(relative.dropFirst(trimmedPrefix.count + 1))
            }
            let components = relative.split(separator: "/", omittingEmptySubsequences: false).map { String($0) }
            for component in components where component.isEmpty || component == "." || component == ".." {
                throw ExtensionPackageError.unsafePath(entry.path)
            }
            guard !components.isEmpty else { continue }
            var contents = Data()
            if !entry.isDirectory {
                contents = try self.contents(of: entry)
            }
            planned.append((components: components, isDirectory: entry.isDirectory, contents: contents))
        }

        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        do {
            for item in planned {
                var url = directory
                for (index, component) in item.components.enumerated() {
                    let isLast = index == item.components.count - 1
                    url = url.appendingPathComponent(component, isDirectory: isLast ? item.isDirectory : true)
                }
                if item.isDirectory {
                    try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
                } else {
                    let parent = url.deletingLastPathComponent()
                    try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
                    if fileManager.fileExists(atPath: url.path) {
                        throw ExtensionPackageError.malformed("two files are named \(item.components.joined(separator: "/"))")
                    }
                    try item.contents.write(to: url)
                }
            }
        } catch {
            try? fileManager.removeItem(at: directory)
            throw error
        }
    }
}
