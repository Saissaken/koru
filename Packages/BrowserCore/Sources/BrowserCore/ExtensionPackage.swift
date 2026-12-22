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
