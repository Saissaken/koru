import BrowserCore
import Foundation
import WebEngine
import WebKit

/// Containers: sign-ins of their own inside the profile, each with its own WebKit store, and the
/// profile's proxy on every store.
extension ProfileSession {
    static func containersStore(in directory: URL) -> JSONFileStore<ContainerList> {
        JSONFileStore(url: directory.appendingPathComponent("Containers.json"))
    }

    /// The WebKit store for a container's tabs, or the profile's own for nil. A tab whose container
    /// was removed still gets a store of its own, never the profile's sign-ins.
    func dataStore(forContainer id: TabContainer.ID?) -> WKWebsiteDataStore {
        guard let id else { return dataStore }
        if let store = containerStores[id] { return store }
        let store = isEphemeral ? WKWebsiteDataStore.nonPersistent() : WKWebsiteDataStore(forIdentifier: id)
        if let proxy { WebEngine.apply(proxy.setting, password: proxy.password, to: store) }
        containerStores[id] = store
        return store
    }

    /// Sends the profile's pages and its containers' through `setting`, or the Mac's own network
    /// settings for nil. Called before the first page loads, and again when the proxy changes.
    func useProxy(_ setting: ProfileProxy?, password: String?) {
        proxy = setting.map { (setting: $0, password: password) }
        for store in [dataStore] + Array(containerStores.values) {
            WebEngine.apply(setting, password: password, to: store)
        }
    }

    /// The profile's store and every container's, for clearing website data.
    var allDataStores: [WKWebsiteDataStore] {
        [dataStore] + containers.containers.map { dataStore(forContainer: $0.id) }
    }

    /// The container `tabs.openInContainer` asked for, made now if it's new.
    func resolveContainer(_ key: String?) -> (container: TabContainer, isNew: Bool) {
        var list = containers
        let resolved = list.resolve(key, base: String(localized: "Container"))
        containers = list
        return resolved
    }

    /// Forgets a container: closes its tabs and lets go of its store. Answers the closed tabs.
    func removeContainer(_ id: TabContainer.ID) -> [Tab.ID] {
        var list = containers
        guard list.remove(id) != nil else { return [] }
        containers = list
        let closing = tabs.tabs.filter { $0.containerID == id }.map(\.id)
        for tab in closing { _ = close(tab) }
        // Closed tabs must not come back with ⇧⌘T into a store that is about to be deleted.
        recentlyClosed.removeAll(inContainer: id)
        containerStores[id] = nil
        return closing
    }
}
