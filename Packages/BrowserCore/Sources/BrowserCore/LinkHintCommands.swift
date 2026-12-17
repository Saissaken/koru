import Foundation

// Click links without the mouse (`LinkHints`, run by the LinkHints feature).
extension CommandID {
    public static let pageLinkHints: CommandID = "page.linkHints"
}

extension CommandCatalog {
    static let linkHintCommands: [CommandDescriptor] = [
        .init(.pageLinkHints, title: "Click a Link with the Keyboard",
              summary: "Puts letters on every link and button in view; type them to click it, Esc to cancel. With newTab, a link opens in a new tab behind this one (⇧⌘J).",
              keywords: ["link hints", "vimium", "keyboard", "click", "follow link", "no mouse", "hint"],
              arguments: [.init("newTab", .boolean, required: false, summary: "Open the link in a new tab behind this one. Default false.")],
              symbol: "keyboard", availableToAgents: false),
    ]
}
