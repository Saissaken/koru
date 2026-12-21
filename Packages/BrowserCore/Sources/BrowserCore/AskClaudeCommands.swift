import Foundation

// Ask Claude about this page: opens the Claude app with a new chat about the current tab.
extension CommandID {
    public static let agentsAskAboutPage: CommandID = "agents.askAboutPage"
}

extension CommandCatalog {
    static let askClaudeCommands: [CommandDescriptor] = [
        .init(.agentsAskAboutPage, title: "Ask Claude About This Page",
              summary: "Opens a new chat in the Claude app with this page's title and address, and your question if you give one, for you to send. When Claude is connected to Koru, the tab is shared with agents so Claude can read it, signed-in content too.",
              keywords: ["claude", "ai", "chat", "question", "explain", "send", "anthropic"],
              arguments: [.init("question", required: false, summary: "The question. Default: none, you type it in Claude."),
                          .init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "bubble.left.and.text.bubble.right", availableToAgents: false),
    ]
}

/// The new chat `agents.askAboutPage` opens in the Claude app, through the link Claude documents:
/// `claude://claude.ai/new?q=…` fills in the message box and waits for the person to send it.
public struct AskClaudePrompt: Equatable, Sendable {
    /// Claude cuts `q` at about 14,000 characters; staying well under keeps the page lines whole.
    public static let maxLength = 12_000

    public var title: String
    public var url: URL
    /// The tab id when the tab is shared with agents and Claude is connected, so it can read the page.
    public var sharedTabID: UUID?
    public var question: String

    public init(title: String, url: URL, sharedTabID: UUID? = nil, question: String = "") {
        self.title = title
        self.url = url
        self.sharedTabID = sharedTabID
        self.question = question
    }

    /// The message: the page first, the question last, so the cursor is where the person types.
    public var text: String {
        var lines = ["About this page: \(title.isEmpty ? url.absoluteString : title)", url.absoluteString]
        if let sharedTabID {
            lines.append("It's open in Koru. Read it with Koru's page_read tool, id \(sharedTabID.uuidString).")
        }
        let header = String(lines.joined(separator: "\n").prefix(Self.maxLength))
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let room = Self.maxLength - header.count - 2
        guard !question.isEmpty, room > 0 else { return header + "\n\n" }
        return header + "\n\n" + question.prefix(room)
    }

    /// The link that opens it in the Claude app. Everything but unreserved characters is
    /// percent-encoded, `+` and `&` too, so the text arrives as typed.
    public var claudeURL: URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let query = text.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "claude://claude.ai/new?q=" + query)
    }
}
