import Foundation

// On-device AI (Apple Intelligence): the PageAssistant feature declares these (`BrowserFeature.commands`), so they're in the
// catalog, ⌘T and MCP only while the feature is in the app (AR-10). Hidden from ⌘T when this Mac can't run it.
extension CommandID {
    public static let aiSummarize: CommandID = "ai.summarize"
    public static let aiTranslate: CommandID = "ai.translate"
    public static let aiAsk: CommandID = "ai.ask"
    public static let aiStop: CommandID = "ai.stop"
    public static let aiCopy: CommandID = "ai.copy"
    public static let aiClose: CommandID = "ai.close"
    public static let aiStatus: CommandID = "ai.status"
}

public enum PageAssistantCommands {
    public static let descriptors: [CommandDescriptor] = [
        .init(.aiSummarize, title: "Summarize Page",
              summary: "Summarizes a page with Apple's on-device model: what it's about and its main points. Private and offline; nothing leaves the Mac. Uses the selected text when there is some. Default: the current tab (the agent's tab for agents).",
              keywords: ["ai", "apple intelligence", "summary", "tldr", "digest", "resumen", "resumir"],
              arguments: [.init("id", required: false, summary: "The tab id. Default: the current tab.")], symbol: "text.append"),
        .init(.aiTranslate, title: "Translate Page",
              summary: "Translates a page, or the selected text, with Apple's on-device model, without sending it anywhere. Default: into the user's language, or English when the page is already in it.",
              keywords: ["ai", "apple intelligence", "translation", "language", "traducir", "traducción"],
              arguments: [.init("language", required: false, summary: "A language code like es, en, fr, de, pt-BR or ja. Default: the user's language."),
                          .init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "translate"),
        .init(.aiAsk, title: "Ask About This Page…",
              summary: "Answers a question about a page with Apple's on-device model, from the page's own text. Private and offline. Asking again about the same page continues the conversation. In ⌘T without a question it opens the card to type one.",
              keywords: ["ai", "apple intelligence", "question", "chat", "explain", "preguntar", "pregunta"],
              arguments: [.init("question", required: false, summary: "The question. Required for agents."),
                          .init("id", required: false, summary: "The tab id. Default: the current tab.")],
              symbol: "bubble.left.and.text.bubble.right"),
        .init(.aiStop, title: "Stop Answering", summary: "Stops the on-device model's answer that's being written.",
              keywords: ["ai", "cancel"], symbol: "stop.circle"),
        .init(.aiCopy, title: "Copy Answer", summary: "Copies the on-device model's last answer.",
              keywords: ["ai", "summary", "translation"], symbol: "doc.on.doc", availableToAgents: false),
        .init(.aiClose, title: "Close Answer", summary: "Closes the answer card over the page and stops it if it's still writing.",
              keywords: ["ai", "dismiss", "hide"], symbol: "xmark.circle", availableToAgents: false),
        .init(.aiStatus, title: "On-Device AI Status",
              summary: "Whether this Mac can run Apple's on-device model, why not if it can't, and the answer shown now.",
              symbol: "apple.intelligence", showsInCommandBar: false),
    ]
}
