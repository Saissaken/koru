import Foundation

/// Popular Chrome extensions that CI installs from the Chrome Web Store and starts on every Mac
/// build (`-ExtensionCheck YES`). docs/EXTENSIONS.md lists them; a test keeps the two in step.
public struct SupportedExtension: Hashable, Sendable {
    /// The Chrome Web Store id.
    public var id: String
    public var name: String
    /// What doesn't work yet, if anything.
    public var note: String

    public init(_ id: String, _ name: String, note: String = "") {
        self.id = id
        self.name = name
        self.note = note
    }
}

public enum SupportedExtensions {
    public static let tested: [SupportedExtension] = [
        .init("ddkjiahejlhfcafbddmgiahcphecmpfh", "uBlock Origin Lite"),
        .init("eimadpbcbfnmbkopoojfekhnkhdbieeh", "Dark Reader"),
        .init("aeblfdkhhhdcdjpifhhbdiojplfjncoa", "1Password", note: "Unlocking with the 1Password app (native messaging) isn't supported yet; sign in in the extension."),
        .init("nngceckbapebfimnlniiiahkandclblb", "Bitwarden"),
        .init("kbfnbcaeplbcioakkpcpgfkobkghlhen", "Grammarly"),
        .init("fmkadmapgofadopljbjfkapdkoienihi", "React Developer Tools", note: "Its DevTools panels need Web Inspector panels, which WebKit doesn't offer extensions."),
        .init("dbepggeogbaibhgnhhndojpepiihcmeb", "Vimium"),
        .init("ldgfbffkinooeloadekpmfoklnobpien", "Raindrop.io"),
        .init("aapbdbdomjkkjkaonfhkkikfgjllcleb", "Google Translate"),
    ]
}
