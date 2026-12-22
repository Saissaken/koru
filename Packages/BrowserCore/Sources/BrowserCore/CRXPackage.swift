import Foundation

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
        var signedHeaderData: [UInt8]?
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
        var crxID: [UInt8]?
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
