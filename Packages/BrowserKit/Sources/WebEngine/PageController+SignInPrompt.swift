import AppKit
import WebKit

/// Sites that ask for a user name and password before the page (HTTP Basic, Digest or NTLM):
/// routers, printers, staging servers, company intranets. WebKit shows nothing by itself, so
/// without this they only ever showed "401 Unauthorized".
extension PageController {
    /// Answers a sign-in challenge from the server. A certificate gets WebKit's own handling unless
    /// it was accepted with Visit Anyway (PageController+CertificateExceptions.swift). A site that
    /// asks for this Mac's certificate gets one the person picks (PageController+ClientCertificates.swift).
    func answer(_ challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let method = challenge.protectionSpace.authenticationMethod
        if method == NSURLAuthenticationMethodServerTrust { return answerServerTrust(challenge) }
        if method == NSURLAuthenticationMethodClientCertificate { return await answerClientCertificate(challenge) }
        let asksForPassword = [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM].contains(method)
        guard asksForPassword else { return (.performDefaultHandling, nil) }
        if challenge.previousFailureCount == 0, let saved = challenge.proposedCredential, saved.hasPassword {
            return (.useCredential, saved)
        }
        // A tab nobody sees (an agent's) can't ask; the site shows its own 401 page.
        guard let window = webView.window, window.isVisible else { return (.performDefaultHandling, nil) }
        guard let credential = await askForPassword(challenge, in: window) else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, credential)
    }

    private func askForPassword(_ challenge: URLAuthenticationChallenge, in window: NSWindow) async -> URLCredential? {
        let space = challenge.protectionSpace
        let alert = NSAlert()
        alert.messageText = String(localized: "Sign in to \(space.host)")
        let secure = space.receivesCredentialSecurely
        var details = secure
            ? String(localized: "The site asks for a user name and password.")
            : String(localized: "The site asks for a user name and password. It doesn't use a secure connection, so others on the network could see them.")
        if challenge.previousFailureCount > 0 {
            details = String(localized: "That user name or password didn't work. Try again.") + "\n\n" + details
        }
        if let realm = space.realm, !realm.isEmpty { details += "\n\n" + String(localized: "The site says: \(realm)") }
        alert.informativeText = details
        alert.addButton(withTitle: String(localized: "Sign In"))
        alert.addButton(withTitle: String(localized: "Cancel"))

        let user = NSTextField(string: challenge.proposedCredential?.user ?? "")
        user.placeholderString = String(localized: "User Name")
        user.contentType = .username
        let password = NSSecureTextField(string: "")
        password.placeholderString = String(localized: "Password")
        password.contentType = .password
        let fields = NSStackView(views: [user, password])
        fields.orientation = .vertical
        fields.spacing = 8
        fields.frame = NSRect(x: 0, y: 0, width: 260, height: 52)
        for field in [user, password] { field.widthAnchor.constraint(equalToConstant: 260).isActive = true }
        alert.accessoryView = fields
        alert.window.initialFirstResponder = user.stringValue.isEmpty ? user : password

        let response = await alert.beginSheetModal(for: window)
        guard response == .alertFirstButtonReturn else { return nil }
        return URLCredential(user: user.stringValue, password: password.stringValue, persistence: .forSession)
    }
}
