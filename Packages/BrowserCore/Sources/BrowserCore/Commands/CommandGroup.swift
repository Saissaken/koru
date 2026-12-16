import Foundation

/// Commands of one area, declared in a file of their own, `Commands/<Group>Commands.swift`, so
/// parallel changes that add different groups don't edit the same lines. See docs/COMMANDS.md.
public struct CommandGroup: Sendable {
    /// Lowercase, usually the area of its ids: `reader` for `reader.open`.
    public let name: String
    public let commands: [CommandDescriptor]

    public init(_ name: String, _ commands: [CommandDescriptor]) {
        self.name = name
        self.commands = commands
    }
}

extension CommandCatalog {
    /// The commands the browser ships with: those in BuiltInCommands.swift, then every group in
    /// `CommandGroup.all`. Features add their own on top.
    public static let builtIn: [CommandDescriptor] = builtInCore + CommandGroup.all.flatMap(\.commands)
}
