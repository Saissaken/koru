import Foundation

/// What a page must keep across a nap, and what keeps it awake. The scripts run in an isolated
/// world, where the page can't see or change them.
public enum HibernationGuards {
    /// True when a field holds text the person typed and hasn't sent: putting the tab to sleep
    /// would lose it. Compares each field with the value the page loaded with.
    public static let unsavedInputScript = """
        const skipped = new Set(['submit', 'button', 'reset', 'image', 'hidden']);
        for (const field of document.querySelectorAll('input, textarea, select')) {
            if (field.disabled || skipped.has(field.type)) continue;
            if (field instanceof HTMLSelectElement) {
                for (const option of field.options) if (option.selected !== option.defaultSelected) return true;
            } else if (field.type === 'checkbox' || field.type === 'radio') {
                if (field.checked !== field.defaultChecked) return true;
            } else if (field.type === 'file') {
                if (field.files && field.files.length > 0) return true;
            } else if (field.value !== field.defaultValue && field.value.trim() !== '') {
                return true;
            }
        }
        const active = document.activeElement;
        return !!(active && active.isContentEditable && active.textContent.trim() !== '');
        """
}

/// A tab's `sessionStorage`, kept in memory (never on disk) while the tab sleeps. Some sites keep
/// the sign-in there, Microsoft 365 among them; a new web view starts with it empty, so without
/// this, waking the tab signed you out.
public struct SessionStorageSnapshot: Equatable, Sendable {
    public var origin: String
    public var items: [String: String]

    /// Larger storage isn't kept: it's not a sign-in, and it would stay in memory.
    public static let maxBytes = 1_000_000
    /// How long after waking the restore script still applies.
    public static let restoreWindow: TimeInterval = 15

    public init(origin: String, items: [String: String]) {
        self.origin = origin
        self.items = items
    }

    /// Returns the main frame's origin and storage as JSON, for `parse`.
    public static let readScript = """
        const items = {};
        try {
            for (let i = 0; i < sessionStorage.length; i++) {
                const key = sessionStorage.key(i);
                items[key] = sessionStorage.getItem(key);
            }
        } catch (error) {}
        return JSON.stringify({ origin: location.origin, items });
        """

    /// nil for an empty storage, a page without an origin (`null`, `about:`), or one too large.
    public static func parse(_ json: String) -> SessionStorageSnapshot? {
        guard json.utf8.count <= maxBytes, let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Decoded.self, from: data),
              decoded.origin.hasPrefix("https://") || decoded.origin.hasPrefix("http://"),
              !decoded.items.isEmpty else { return nil }
        return SessionStorageSnapshot(origin: decoded.origin, items: decoded.items)
    }

    private struct Decoded: Decodable {
        var origin: String
        var items: [String: String]
    }

    /// A document-start script that puts the storage back when the woken page loads: only on the
    /// same origin, only into an empty storage, and only until `expiresAt`.
    public func restoreScript(expiresAt: Date) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let origin = (try? encoder.encode(origin)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        let items = (try? encoder.encode(items)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
        let deadline = Int((expiresAt.timeIntervalSince1970 * 1000).rounded())
        return """
            // \(Self.restoreMarker)
            (() => {
                if (Date.now() > \(deadline) || location.origin !== \(origin)) return;
                try {
                    if (sessionStorage.length > 0) return;
                    const items = \(items);
                    for (const key of Object.keys(items)) sessionStorage.setItem(key, items[key]);
                } catch (error) {}
            })();
            """
    }

    /// Marks restore scripts, so script counts and cleanup can tell them apart.
    public static let restoreMarker = "koru-session-restore"
}
