import BrowserCore
import Foundation

/// Search by meaning in ⌘T: pages that match what you typed by what they're about.
extension BrowserModel {
    /// Lines for pages related by meaning, to show under ⌘T's other lines. Slower than the
    /// keyword lines (a model reads the text), so the command bar asks for them a moment later.
    public func relatedSuggestions(for text: String) async -> [CommandSuggestion] {
        // The recently closed list and the Archive show only their own tabs.
        guard commandBar?.mode != .recentlyClosed, commandBar?.mode != .archived else { return [] }
        let session = session
        let found = await session.semantic.search(text)
        guard !found.hits.isEmpty else { return [] }
        return SemanticRanking.related(found.hits, indexSize: found.searched, tabs: session.tabs.tabs, excluding: session.tabs.selectedID)
    }

    /// Loads the model when ⌘T opens, so the first related pages don't wait for it.
    func prewarmSearchByMeaning() {
        guard settings.searchesByMeaning else { return }
        Task.detached(priority: .utility) { await SemanticEngine.shared.prewarm() }
    }

    /// Off deletes every profile's index; on starts building them again.
    func searchByMeaningChanged() {
        for session in profileStore.sessions.values {
            if settings.searchesByMeaning {
                session.semantic.start()
            } else {
                session.semantic.clear()
            }
        }
    }

    func runSemanticCommand(_ invocation: CommandInvocation) async throws -> CommandResult {
        switch invocation.id {
        case .searchMeaning:
            settings.searchesByMeaning = invocation.boolean("enabled") ?? !settings.searchesByMeaning
            return CommandResult(settings.searchesByMeaning
                ? String(localized: "Search by meaning is on.")
                : String(localized: "Search by meaning is off. Its index was deleted."))
        case .searchMeaningStatus:
            let indexer = session.semantic
            let conditions = SystemConditions.current()
            return try .json(SemanticStatus(
                enabled: settings.searchesByMeaning,
                model: indexer.index.modelID.isEmpty ? nil : indexer.index.modelID,
                indexedPages: indexer.index.count,
                waitingPages: indexer.pendingCount,
                waitingFor: IndexingPolicy.reasonToWait(conditions)
            ))
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }
}

extension BrowserModel {
    static let semanticSearchCommands = [
        CommandRunner([.searchMeaning, .searchMeaningStatus]) { model, invocation, _ in try await model.runSemanticCommand(invocation) },
    ]
}
