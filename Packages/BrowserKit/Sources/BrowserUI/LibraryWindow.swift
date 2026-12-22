import AppKit
import BrowserCore
import SwiftUI

/// The Library (`library.show`, ⌘Y): history grouped by day, part of the day and site, then
/// downloads, the Archive and recently closed tabs, in one window. Every row runs a command.
/// See docs/features/library.md.
extension BrowserModel {
    func runLibraryCommand(_ invocation: CommandInvocation) throws -> CommandResult {
        let raw = invocation.string("section") ?? ""
        guard raw.isEmpty || LibrarySection(argument: raw) != nil else {
            throw CommandError.invalidValue("history, downloads, archive or closed", raw)
        }
        commandBar = nil
        LibraryWindowController.shared.show(for: self, section: LibrarySection(argument: raw))
        return CommandResult()
    }
}

/// What the Library window shows: the window it speaks for, the section and the search.
@MainActor
@Observable
final class LibraryState {
    weak var model: BrowserModel?
    var section = LibrarySection.history
    var query = ""
    @ObservationIgnored private var cache: (key: String, days: [HistoryDay])?

    /// The history grouped for the search, worked out again only when a visit or the search changes.
    func days(of history: BrowsingHistory) -> [HistoryDay] {
        let first = history.entries.first
        let key = [String(history.entries.count), first?.url.absoluteString ?? "", first?.title ?? "",
                   String(first?.lastVisitedAt.timeIntervalSince1970 ?? 0), query].joined(separator: "\n")
        if let cache, cache.key == key { return cache.days }
        let days = history.grouped(matching: query)
        cache = (key, days)
        return days
    }

    /// Runs a row's command in the window it speaks for, and brings that window forward to show it.
    func run(_ invocation: CommandInvocation) {
        guard let model else { return }
        model.perform(invocation)
        let window = NSApp.windows.first { ($0.windowController as? BrowserWindowController)?.model === model }
        window?.makeKeyAndOrderFront(nil)
    }
}

/// One Library window for the app. It shows the profile of the browser window that opened it.
@MainActor
final class LibraryWindowController: NSWindowController {
    static let shared = LibraryWindowController()
    private let state = LibraryState()

    private init() {
        let controller = NSHostingController(rootView: LibraryView(state: state))
        controller.sizingOptions = []
        // The section picker and the search field live in the window's toolbar, as in Apple's apps.
        controller.sceneBridgingOptions = [.toolbars]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "Library")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 420, height: 360)
        window.setContentSize(NSSize(width: 560, height: 620))
        window.center()
        window.setFrameAutosaveName("KoruLibrary")
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(for model: BrowserModel, section: LibrarySection?) {
        state.model = model
        if let section { state.section = section }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct LibraryView: View {
    @Bindable var state: LibraryState

    var body: some View {
        Group {
            if let model = state.model {
                content(model)
            } else {
                // The window it spoke for closed.
                Text("Open the Library from a browser window to see its pages.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .historySearch(isShown: state.section == .history, query: $state.query)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Section", selection: $state.section) {
                    Text("History").tag(LibrarySection.history)
                    Text("Downloads").tag(LibrarySection.downloads)
                    Text("Archive").tag(LibrarySection.archive)
                    Text("Recently Closed").tag(LibrarySection.closed)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Library"))
    }

    @ViewBuilder private func content(_ model: BrowserModel) -> some View {
        switch state.section {
        case .history:
            LibraryHistory(state: state, model: model)
        case .downloads:
            LibraryList(isEmpty: model.downloads.items.isEmpty, empty: "No downloads yet.") {
                ForEach(model.downloads.items) { item in DownloadRow(item: item, model: model) }
            }
        case .archive:
            LibraryList(isEmpty: model.session.archivedTabs.isEmpty, empty: "Tabs you don't use for a while are archived here.") {
                ForEach(model.session.archivedTabs) { tab in
                    LibraryRow(title: tab.displayTitle, url: tab.url, keepsOnDisk: !model.isPrivate) { state.run(CommandInvocation(.tabsRestoreArchived, ["id": .string(tab.id.uuidString)])) }
                }
            }
        case .closed:
            let closed = model.session.recentlyClosedTabs
            LibraryList(isEmpty: closed.isEmpty, empty: "Tabs you close show here until you quit.") {
                ForEach(closed) { tab in
                    LibraryRow(title: tab.displayTitle, url: tab.url, keepsOnDisk: !model.isPrivate) { state.run(CommandInvocation(.tabsReopen, ["id": .string(tab.id.uuidString)])) }
                }
            }
        }
    }
}

/// History by day, part of the day and site. A site with several pages folds them under it.
private struct LibraryHistory: View {
    let state: LibraryState
    let model: BrowserModel

    var body: some View {
        let query = state.query
        let days = state.days(of: model.session.history)
        LibraryList(isEmpty: days.isEmpty, empty: query.isEmpty ? "Pages you visit show here." : "No pages match.") {
            ForEach(days) { day in
                Text(day.day, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.body.weight(.semibold))
                    .padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
                ForEach(day.parts) { part in
                    Text(part.part.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                    ForEach(part.sites) { site in
                        if site.entries.count == 1, let entry = site.entries.first {
                            LibraryRow(title: entry.title.isEmpty ? site.site : entry.title, url: entry.url) { open(entry.url) }
                        } else {
                            DisclosureGroup {
                                ForEach(site.entries) { entry in
                                    LibraryRow(title: entry.title.isEmpty ? entry.url.absoluteString : entry.title, url: entry.url) { open(entry.url) }
                                }
                            } label: {
                                Text("\(site.site) · \(site.entries.count) pages")
                                    .font(.body)
                            }
                        }
                    }
                }
            }
        }
    }

    private func open(_ url: URL) {
        state.run(CommandInvocation(.tabsOpen, ["text": .string(url.absoluteString), "newTab": .boolean(true)]))
    }
}

private extension View {
    /// The toolbar's search field, shown only while History is in front: the other sections have nothing to search.
    @ViewBuilder
    func historySearch(isShown: Bool, query: Binding<String>) -> some View {
        if isShown {
            searchable(text: query, placement: .toolbar, prompt: Text("Search History"))
        } else {
            self
        }
    }
}

private struct LibraryList<Rows: View>: View {
    let isEmpty: Bool
    let empty: LocalizedStringKey
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        if isEmpty {
            Text(empty)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) { rows() }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
            }
        }
    }
}

/// A page in the Library: its icon, title and site. A click runs `open`.
private struct LibraryRow: View {
    let title: String
    let url: URL?
    /// False for a private window's tabs: their icons never reach the disk.
    var keepsOnDisk = true
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: 8) {
                FaviconView(url: url, keepsOnDisk: keepsOnDisk)
                    .frame(width: 16, height: 16)
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                Text(url?.host ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .font(.body)
            .padding(.horizontal, 6)
            .frame(height: 28)
            .background { RowHighlight(isSelected: false, hovering: hovering) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(url?.absoluteString ?? "")
        .onHover { hovering = $0 }
    }
}

extension PartOfDay {
    var title: String {
        switch self {
        case .night: String(localized: "Night")
        case .morning: String(localized: "Morning")
        case .afternoon: String(localized: "Afternoon")
        case .evening: String(localized: "Evening")
        }
    }
}

extension BrowserModel {
    static let libraryCommands = [
        CommandRunner([.libraryShow]) { model, invocation, _ in try model.runLibraryCommand(invocation) },
    ]
}
