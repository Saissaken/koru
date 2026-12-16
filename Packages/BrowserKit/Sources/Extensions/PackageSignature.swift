import BrowserCore
import CryptoKit
import Foundation
import Security

/// Checks a .crx's signatures, as Chrome does: the developer's key (the one its id comes from)
/// must sign it, and a package from the Chrome Web Store must carry the store's signature too.
enum PackageSignature {
    static func verify(_ package: CRXPackage, requireWebStore: Bool) throws {
        let message = package.signedMessage
        guard package.proofs.contains(where: { $0.isDeveloperKey && isValid($0, message: message) }) else {
            throw ExtensionInstaller.Failure.unsigned
        }
        if requireWebStore, !package.proofs.contains(where: { $0.isWebStoreKey && isValid($0, message: message) }) {
            throw ExtensionInstaller.Failure.notFromWebStore
        }
    }

    static func isValid(_ proof: CRXPackage.Proof, message: Data) -> Bool {
        switch proof.algorithm {
        case .rsaSHA256:
            guard let raw = rsaKey(fromSPKI: [UInt8](proof.publicKey)) else { return false }
            let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
            guard let key = SecKeyCreateWithData(Data(raw) as CFData, attributes as CFDictionary, nil) else { return false }
            return SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, message as CFData, proof.signature as CFData, nil)
        case .ecdsaSHA256:
            guard let key = try? P256.Signing.PublicKey(derRepresentation: proof.publicKey),
                  let signature = try? P256.Signing.ECDSASignature(derRepresentation: proof.signature) else { return false }
            return key.isValidSignature(signature, for: message)
        }
    }

    /// Security wants the bare RSA key (PKCS #1); the package carries it inside a SubjectPublicKeyInfo:
    /// SEQUENCE { SEQUENCE { algorithm }, BIT STRING { 0, key } }.
    static func rsaKey(fromSPKI der: [UInt8]) -> [UInt8]? {
        guard let outer = value(of: 0x30, in: der, at: 0), let algorithm = value(of: 0x30, in: der, at: outer.start),
              let bits = value(of: 0x03, in: der, at: algorithm.end), bits.end <= outer.end,
              bits.end > bits.start, der[bits.start] == 0 else { return nil }
        return Array(der[(bits.start + 1)..<bits.end])
    }

    /// Where the value of the DER item with `tag` at `offset` starts and ends.
    private static func value(of tag: UInt8, in der: [UInt8], at offset: Int) -> (start: Int, end: Int)? {
        guard offset + 2 <= der.count, der[offset] == tag else { return nil }
        var index = offset + 1
        var length = Int(der[index])
        index += 1
        if length & 0x80 != 0 {
            let count = length & 0x7F
            guard count > 0, count <= 4, index + count <= der.count else { return nil }
            length = 0
            for _ in 0..<count {
                length = (length << 8) | Int(der[index])
                index += 1
            }
        }
        guard length <= der.count - index else { return nil }
        return (index, index + length)
    }
}
