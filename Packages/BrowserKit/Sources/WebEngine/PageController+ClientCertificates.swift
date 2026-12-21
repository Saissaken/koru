import AppKit
import BrowserCore
import Security
import WebKit

/// Sites that ask for a certificate from this Mac: smart cards, some banks, government portals and
/// company sign-in. WKWebView's default handling sends none, so these sites refused Koru while
/// Safari offered the Keychain's identities. Koru now looks in the Keychain (smart cards included)
/// for identities the site accepts (its list of issuers) and asks which one to send, like Safari.
extension PageController {
    /// The answer for one host, kept until Koru quits: a certificate, or Don't Send.
    private enum CertificateChoice {
        case send(URLCredential)
        case none
    }

    /// Choices per website data store, so a profile, a container or a private window never reuses
    /// a certificate picked in another. A store that goes away takes its choices with it.
    private final class CertificateChoices {
        var made: [String: CertificateChoice] = [:]
        /// A sheet on screen for a host: the page's other connections wait for its answer.
        var asking: [String: Task<CertificateChoice, Never>] = [:]
    }

    private static let choicesByStore = NSMapTable<WKWebsiteDataStore, CertificateChoices>.weakToStrongObjects()

    func answerClientCertificate(_ challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        // A tab nobody sees (an agent's) never sends a certificate, not even one picked before.
        guard let window = webView.window, window.isVisible else { return (.performDefaultHandling, nil) }
        let store = webView.configuration.websiteDataStore
        let choices = Self.choicesByStore.object(forKey: store) ?? CertificateChoices()
        Self.choicesByStore.setObject(choices, forKey: store)
        let space = challenge.protectionSpace
        let key = "\(space.host):\(space.port)"
        // The site refused the certificate sent: forget it and ask again.
        if challenge.previousFailureCount > 0 { choices.made[key] = nil }

        let choice: CertificateChoice
        if let made = choices.made[key] {
            choice = made
        } else if let pending = choices.asking[key] {
            choice = await pending.value
        } else {
            let identities = Self.keychainIdentities(issuers: space.distinguishedNames ?? [])
            // Nothing to offer: the site decides without a certificate, as before.
            guard !identities.isEmpty else { return (.performDefaultHandling, nil) }
            let task = Task { @MainActor in
                guard let identity = await askForIdentity(identities, host: space.host, in: window) else { return CertificateChoice.none }
                return .send(URLCredential(identity: identity, certificates: Self.intermediates(of: identity), persistence: .forSession))
            }
            choices.asking[key] = task
            choice = await task.value
            choices.asking[key] = nil
            choices.made[key] = choice
        }
        switch choice {
        case .send(let credential): return (.useCredential, credential)
        case .none: return (.performDefaultHandling, nil)
        }
    }

    /// The Keychain's identities (a certificate with its private key), smart cards included,
    /// issued by one of `issuers` when the site names any. Expired certificates are left out.
    private static func keychainIdentities(issuers: [Data]) -> [SecIdentity] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassIdentity,
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll,
            kSecMatchValidOnDate as String: Date(),
        ]
        if !issuers.isEmpty { query[kSecMatchIssuers as String] = issuers }
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
              let items = found as? [AnyObject] else { return [] }
        return items.compactMap { item in
            guard CFGetTypeID(item) == SecIdentityGetTypeID() else { return nil }
            // swiftlint:disable:next force_cast - CF types can't be cast with as?; the type id was just checked.
            return (item as! SecIdentity)
        }
    }

    /// The certificates between the identity's own and its root, which servers that trust only
    /// the root need to see. Empty when the chain can't be built: the server then decides.
    private static func intermediates(of identity: SecIdentity) -> [Any] {
        var certificate: SecCertificate?
        var trust: SecTrust?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate,
              SecTrustCreateWithCertificates(certificate, SecPolicyCreateBasicX509(), &trust) == errSecSuccess, let trust else { return [] }
        _ = SecTrustEvaluateWithError(trust, nil) // builds the chain; trust itself is the server's call
        let chain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? []
        // Without the identity's own certificate, which the credential already carries, and the root.
        return Array(chain.dropFirst().dropLast())
    }

    private func askForIdentity(_ identities: [SecIdentity], host: String, in window: NSWindow) async -> SecIdentity? {
        let alert = NSAlert()
        alert.messageText = String(localized: "\(host) asks for a certificate")
        alert.informativeText = String(localized: "Choose the certificate that identifies you to this website. It is sent only to this website, until Koru quits.")
        alert.addButton(withTitle: String(localized: "Continue"))
        alert.addButton(withTitle: String(localized: "Don't Send"))
        let menu = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 26), pullsDown: false)
        // Through the menu: the button's own addItem drops a second certificate with the same name.
        for identity in identities { menu.menu?.addItem(NSMenuItem(title: Self.name(of: identity), action: nil, keyEquivalent: "")) }
        alert.accessoryView = menu
        let response = await alert.beginSheetModal(for: window)
        guard response == .alertFirstButtonReturn, identities.indices.contains(menu.indexOfSelectedItem) else { return nil }
        return identities[menu.indexOfSelectedItem]
    }

    private static func name(of identity: SecIdentity) -> String {
        var certificate: SecCertificate?
        guard SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess, let certificate,
              let summary = SecCertificateCopySubjectSummary(certificate) as String? else {
            return String(localized: "Unnamed Certificate")
        }
        return summary
    }
}
