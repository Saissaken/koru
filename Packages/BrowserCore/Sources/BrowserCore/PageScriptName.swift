import Foundation

/// Names Koru gives to things a web page can see, like a script message handler in the page's
/// own world (`window.webkit.messageHandlers.<name>`). A fixed name such as `koruConsole` lets any
/// site check for it and tell that you use Koru, so each is random and new on every launch.
/// Handlers in Koru's own isolated worlds are invisible to pages and keep their fixed names.
public enum PageScriptName {
    /// Fixed names earlier builds used in the page world. New names never match them.
    public static let retiredNames: Set<String> = ["koruConsole", "koruNotifications", "__koruNotificationEvent", "koruWebRTC"]

    private static let letters = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
    private static let digits = Array("0123456789")

    /// A random JavaScript identifier: a letter, then letters and digits; 16 characters in all,
    /// about 95 bits, so a page can't guess it.
    public static func random<Generator: RandomNumberGenerator>(using generator: inout Generator) -> String {
        let alphanumerics = letters + digits
        var name = ""
        repeat {
            name = String(letters.randomElement(using: &generator) ?? "k")
            for _ in 1..<16 { name.append(alphanumerics.randomElement(using: &generator) ?? "0") }
        } while retiredNames.contains(name)
        return name
    }

    public static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        return random(using: &generator)
    }

    /// Whether `name` is a plain JavaScript identifier made of ASCII letters and digits.
    public static func isPlainIdentifier(_ name: String) -> Bool {
        guard let first = name.first, letters.contains(first) else { return false }
        return name.allSatisfy { letters.contains($0) || digits.contains($0) }
    }

    /// `name` as a JavaScript string literal, for `window.webkit.messageHandlers[<literal>]` in a
    /// script: the name is never pasted into code as is.
    public static func literal(_ name: String) -> String {
        ErrorPage.javaScriptString(name)
    }
}
