import BrowserCore
import CommonCrypto
import Foundation
import Security

/// The key Chrome and Arc encrypt cookie values with. Its password is in the login Keychain
/// ("Arc Safe Storage"); reading it makes macOS ask the person once. The key stays in memory
/// for one import and is never saved or logged.
struct ChromiumCookieKey {
    enum Failure: Error, CustomStringConvertible {
        case denied
        case notFound
        case keychain(OSStatus)
        case derivation

        var description: String {
            switch self {
            case .denied: "macOS didn't allow reading the sign-in key."
            case .notFound: "The browser's sign-in key isn't in the Keychain."
            case .keychain(let status): "The Keychain answered \(status)."
            case .derivation: "The sign-in key couldn't be made."
            }
        }
    }

    private let key: Data

    /// Reads the password from the Keychain (macOS shows its prompt) and derives the key.
    init(source: ImportSource) throws {
        guard let service = source.keychainService else { throw Failure.notFound }
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        if let account = source.keychainAccount { query[kSecAttrAccount as String] = account }
        var item: CFTypeRef?
        var status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            // Some builds file the item under another account name.
            query.removeValue(forKey: kSecAttrAccount as String)
            status = SecItemCopyMatching(query as CFDictionary, &item)
        }
        switch status {
        case errSecSuccess: break
        case errSecItemNotFound: throw Failure.notFound
        case errSecUserCanceled, errSecAuthFailed, errSecInteractionNotAllowed: throw Failure.denied
        default: throw Failure.keychain(status)
        }
        guard let password = item as? Data, !password.isEmpty else { throw Failure.notFound }
        key = try Self.derive(password)
    }

    private static func derive(_ password: Data) throws -> Data {
        var derived = Data(count: ChromiumData.keyLength)
        let salt = [UInt8](ChromiumData.keySalt)
        let secret = [Int8](password.map { Int8(bitPattern: $0) })
        let status = derived.withUnsafeMutableBytes { out -> Int32 in
            guard let base = out.bindMemory(to: UInt8.self).baseAddress else { return -1 }
            return CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.count, salt, salt.count,
                                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1), UInt32(ChromiumData.keyRounds),
                                        base, ChromiumData.keyLength)
        }
        guard status == 0 else { throw Failure.derivation }
        return derived
    }

    /// Decrypts an `encrypted_value`. Nil when it isn't in the macOS format or doesn't decrypt.
    func decrypt(_ encrypted: Data) -> Data? {
        guard let ciphertext = ChromiumData.ciphertext(encrypted), !ciphertext.isEmpty else { return nil }
        let input = [UInt8](ciphertext)
        let keyBytes = [UInt8](key)
        let iv = [UInt8](ChromiumData.initializationVector)
        let capacity = input.count + kCCBlockSizeAES128
        var output = [UInt8](repeating: 0, count: capacity)
        var moved = 0
        let status = CCCrypt(CCOperation(kCCDecrypt), CCAlgorithm(kCCAlgorithmAES128), CCOptions(kCCOptionPKCS7Padding),
                             keyBytes, keyBytes.count, iv, input, input.count, &output, capacity, &moved)
        guard status == CCCryptorStatus(kCCSuccess) else { return nil }
        return Data(output.prefix(moved))
    }
}
