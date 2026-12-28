import BrowserCore
import WebEngine

/// A proxy for each profile (`ProfileProxy`): Settings › Profiles, ⌘T "Set Profile Proxy"
/// (`profiles.setProxy`) and "Remove Profile Proxy" (`profiles.clearProxy`). The setting lives
/// on the profile, its password in the Keychain.
extension BrowserModel {
    static let profileProxyCommands = [
        CommandRunner([.profilesSetProxy, .profilesClearProxy]) { model, invocation, _ in
            try model.runProfileProxyCommand(invocation)
        },
    ]

    func runProfileProxyCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        let profile = try invocation.string("profile").map(findProfile) ?? activeProfile
        guard invocation.id == .profilesSetProxy else {
            updateProfile(profile.id) { $0.proxy = nil }
            ProxyPasswords.set(nil, for: profile.id)
            useProxy(of: profile.id)
            return CommandResult("\(profile.name) uses the Mac's own network settings again. Pages already open may keep their old connections until Koru restarts.")
        }
        guard let port = invocation.integer("port") else { throw CommandError.missingArgument("port") }
        let proxy = try ProfileProxy.parse(kind: invocation.string("type") ?? "http", host: invocation.string("host") ?? "",
                                           port: port, username: invocation.string("username"))
        if proxy.username == nil {
            ProxyPasswords.set(nil, for: profile.id)
        } else if let password = invocation.string("password") {
            guard ProxyPasswords.set(password, for: profile.id) else {
                throw CommandError.unavailable("The Keychain didn't keep the proxy password.")
            }
        }
        updateProfile(profile.id) { $0.proxy = proxy }
        useProxy(of: profile.id)
        return CommandResult("\(profile.name) now goes through \(proxy.summary). HTTP/3 connections don't use the proxy, and pages already open may keep their old connections until Koru restarts.")
    }

    /// Puts the profile's proxy on its open session, if it has one; a session made later gets it
    /// when it starts.
    func useProxy(of id: Profile.ID, in session: ProfileSession? = nil) {
        guard let session = session ?? profileStore.sessions[id] else { return }
        let proxy = profiles.profile(id)?.proxy
        session.useProxy(proxy, password: proxy?.username == nil ? nil : ProxyPasswords.password(for: id))
    }

    /// The proxy a site's icon goes through (`FaviconStore.proxy`): that of a profile with a proxy
    /// that has the site open, else the proxy of the profile on screen, whose lists (history, ⌘T)
    /// show sites too. Koru's own request for the icon never shows your address to a site you see
    /// through a proxy (NAV4-1).
    func faviconProxy(forHost host: String) -> (setting: ProfileProxy, password: String?)? {
        let proxied = liveSessions.filter { $0.proxy != nil }
        guard !proxied.isEmpty else { return nil }
        let showing = proxied.first { candidate in
            candidate.tabs.tabs.contains { tab in
                guard let name = tab.url?.host else { return false }
                return HostName.withoutWWW(name.lowercased()) == host
            }
        }
        return (showing ?? session).proxy
    }
}
