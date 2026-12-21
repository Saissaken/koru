import BrowserCore
import Foundation
import WebKit

/// Containers: tabs with sign-ins of their own inside the active profile.
extension BrowserModel {
    func runContainerCommand(_ invocation: CommandInvocation, from source: CommandSource = .user) async throws -> CommandResult {
        // Agents list the containers of the profile they work in, never a private window's (AGT3-3).
        let session = source.isAgent ? agentSession : self.session
        switch invocation.id {
        case .tabsOpenInContainer:
            let url = try containerPageURL(invocation.string("text"))
            commandBar = nil
            let container = session.resolveContainer(invocation.string("container")).container
            let opened = session.open(url, inContainer: container.id)
            return try .json(tabInfos(of: session).first { $0.id == opened })
        case .containersList:
            return try .json(containerInfos(of: session))
        case .containersRemove:
            let key = invocation.string("container") ?? ""
            guard let container = session.containers.find(key) else { throw CommandError.invalidValue("container", key) }
            commandBar = nil
            _ = session.removeContainer(container.id)
            if !session.isEphemeral { try? await WKWebsiteDataStore.remove(forIdentifier: container.id) }
            return CommandResult(String(localized: "Removed \(container.name) with its sign-ins."))
        default:
            throw CommandError.unknownCommand(invocation.id)
        }
    }

    /// The page to open: what was typed, or the current tab's page.
    private func containerPageURL(_ text: String?) throws -> URL {
        if let text, !text.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let url = settings.searchShortcuts.url(for: text) ?? AddressInput.url(for: text, searchEngine: settings.searchEngine) else {
                throw CommandError.invalidValue("address or search", text)
            }
            return url
        }
        guard let url = tabs.selected?.url else { throw CommandError.unavailable("No page is open. Give an address with text.") }
        return url
    }

    func containerInfos(of session: ProfileSession) -> [ContainerInfo] {
        session.containers.containers.map { container in
            ContainerInfo(id: container.id, name: container.name, color: container.color?.rawValue,
                          tabCount: session.tabs.tabs.count { $0.containerID == container.id })
        }
    }

    /// ⌘T's containers for Remove TabContainer.
    var containerChoices: [CommandChoice] {
        session.containers.containers.map { CommandChoice(.string($0.id.uuidString), title: $0.name) }
    }
}

struct ContainerInfo: Encodable {
    var id: UUID
    var name: String
    /// Its dot's color, like `teal`.
    var color: String?
    var tabCount: Int
}

extension BrowserModel {
    static let containerCommands = [
        CommandRunner([.tabsOpenInContainer, .containersList, .containersRemove]) { model, invocation, source in try await model.runContainerCommand(invocation, from: source) },
    ]
}
