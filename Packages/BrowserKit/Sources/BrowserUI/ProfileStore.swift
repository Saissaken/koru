import BrowserCore
import Foundation
import Observation

/// The profiles and their files (AR-09): Profiles.json, each profile's folder, and the session of
/// every profile opened since launch. The model connects each new session with `onOpen`.
@MainActor
@Observable
final class ProfileStore {
    /// Every profile, in the sidebar's order, with the active one and the agents'. Saved on change.
    var profiles: ProfileList {
        didSet {
            guard profiles != oldValue else { return }
            store.save(profiles, with: .shared)
            if profiles.activeID != oldValue.activeID { onActiveChange?() }
        }
    }
    /// The profiles opened since launch, each made on first use by `session(for:)`.
    @ObservationIgnored private(set) var sessions: [Profile.ID: ProfileSession] = [:]
    /// Connects a session the store just made to the rest of the browser. Set by the model.
    @ObservationIgnored var onOpen: ((ProfileSession) -> Void)?
    /// Another profile became the active one. Set by the model, which moves the front window to it.
    @ObservationIgnored var onActiveChange: (() -> Void)?
    @ObservationIgnored let directory: URL
    @ObservationIgnored private let store: JSONFileStore<ProfileList>

    init(directory: URL) {
        self.directory = directory
        store = JSONFileStore(url: directory.appendingPathComponent("Profiles.json"))
        let loaded = store.load()
        // Missing or unreadable (set aside by the store): rebuild from the profile folders on disk,
        // so a damaged Profiles.json never orphans every profile's tabs and sign-ins.
        let list = loaded ?? ProfileList.recovered(folderNames: Self.profileFolderNames(in: directory))
        profiles = list
        if loaded == nil {
            store.save(list, with: .shared)
            Self.migrateSingleSession(in: directory, to: Self.folder(of: list.activeID, in: directory))
        }
    }

    /// The folder where a profile keeps its files.
    func folder(of id: Profile.ID) -> URL { Self.folder(of: id, in: directory) }

    /// The profile's session, opened and connected on first use.
    func session(for id: Profile.ID) -> ProfileSession {
        if let session = sessions[id] { return session }
        let session = ProfileSession(profileID: id, directory: folder(of: id))
        sessions[id] = session
        onOpen?(session)
        return session
    }

    /// Adds a profile restored from a backup, with its tabs and favorites, and switches to it.
    func add(_ profile: Profile, tabs: TabList, library: ProfileLibrary) {
        let session = ProfileSession(profileID: profile.id, directory: folder(of: profile.id), tabs: tabs, library: library)
        sessions[profile.id] = session
        onOpen?(session)
        profiles.add(profile)
    }

    /// The profile with its tabs and favorites as they are now, for a backup file.
    func backup(of id: Profile.ID) -> ProfileBackup? {
        guard let profile = profiles.profile(id) else { return nil }
        let session = session(for: id)
        session.saveNow()
        return ProfileBackup(profile: profile, tabs: session.tabs, library: session.library)
    }

    /// Removes a profile and its folder, after stopping its saves and pages. Returns its containers,
    /// whose website data the caller removes with the profile's.
    func delete(_ id: Profile.ID) -> [TabContainer] {
        // An open profile's containers may not be on disk yet: its writes are still queued.
        var containers = ProfileSession.containersStore(in: folder(of: id)).load(with: .shared)?.containers ?? []
        if let session = sessions.removeValue(forKey: id) {
            containers = session.containers.containers
            session.cancelSave()
            session.discardAllPages()
        }
        profiles.remove(id)
        try? FileManager.default.removeItem(at: folder(of: id))
        SleepingCopies.removeCopies(of: id)
        return containers
    }

    /// Hands every open profile's files to the background writer, every page's history included.
    func saveAll() {
        for session in sessions.values {
            session.saveNow(capturingAll: true)
            session.semantic.saveNow()
        }
    }

    private static func folder(of id: Profile.ID, in directory: URL) -> URL {
        directory.appendingPathComponent("Profiles", isDirectory: true).appendingPathComponent(id.uuidString, isDirectory: true)
    }

    /// Builds before profiles kept their tabs in one Session.json at the top level.
    private static func migrateSingleSession(in directory: URL, to profileDirectory: URL) {
        let old = directory.appendingPathComponent("Session.json")
        guard FileManager.default.fileExists(atPath: old.path) else { return }
        try? FileManager.default.createDirectory(at: profileDirectory, withIntermediateDirectories: true)
        try? FileManager.default.moveItem(at: old, to: profileDirectory.appendingPathComponent("Session.json"))
    }

    private static func profileFolderNames(in directory: URL) -> [String] {
        let profiles = directory.appendingPathComponent("Profiles", isDirectory: true)
        return (try? FileManager.default.contentsOfDirectory(atPath: profiles.path)) ?? []
    }
}
