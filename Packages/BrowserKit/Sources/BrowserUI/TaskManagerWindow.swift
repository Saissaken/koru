import AppKit
import BrowserCore
import SwiftUI
import WebEngine

/// The task manager (`tabs.taskManager`): the active profile's tabs with the memory and processor
/// their web processes use, heaviest first. Rows put a tab to sleep or close it through
/// `tabs.sleep` and `tabs.close`. Agents get the same rows as JSON. See docs/features/task-manager.md.
extension BrowserModel {
    func runTaskManagerCommand(from source: CommandSource) async throws -> CommandResult {
        guard source.isAgent else {
            commandBar = nil
            TaskManagerWindowController.shared.show(for: self)
            return CommandResult()
        }
        // Agents see only their tabs and the ones shared with them, in their profile, like tabs.list.
        // One reading has no processor share yet: read twice, a second apart.
        let session = agentSession
        var manager = TaskManager()
        _ = taskManagerRows(of: session, with: &manager)
        try? await Task.sleep(for: .seconds(1))
        return try .json(taskManagerRows(of: session, with: &manager).filter { agents.activity.mayUse($0.id) })
    }

    /// A session's rows, read now: tabs in sidebar order, with what macOS says about each awake
    /// tab's web process.
    func taskManagerRows(of session: ProfileSession, with manager: inout TaskManager) -> [TaskManager.Row] {
        let lines = session.tabs.tabs.map { TaskManager.TabLine(id: $0.id, title: $0.displayTitle) }
        let awake = session.awakeIDs
        var readings: [Tab.ID: TaskManager.Reading] = [:]
        var known: [pid_t: TaskManager.Reading] = [:]
        for id in awake {
            guard let pid = session.awakePage(id)?.webProcessID else { continue }
            let reading = known[pid] ?? TaskManager.Reading(process: pid, cpuTime: PageController.processorTime(of: pid),
                                                            memory: PageController.residentMemory(of: pid))
            known[pid] = reading
            readings[id] = reading
        }
        return manager.rows(tabs: lines, awake: awake, readings: readings, now: Date())
    }
}

extension BrowserModel {
    static let taskManagerCommands = [
        CommandRunner([.tabsTaskManager]) { model, _, source in try await model.runTaskManagerCommand(from: source) },
    ]
}

/// What the window shows, read again every 2 seconds while it is open.
@MainActor
@Observable
final class TaskManagerState {
    weak var model: BrowserModel?
    var rows: [TaskManager.Row] = []
    var selection: Set<Tab.ID> = []
    @ObservationIgnored private var manager = TaskManager()
    @ObservationIgnored private var refresh: Task<Void, Never>?

    func start() {
        manager = TaskManager()
        read()
        refresh?.cancel()
        refresh = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(TaskManager.interval), tolerance: .seconds(0.5))
                self?.read()
            }
        }
    }

    func stop() {
        refresh?.cancel()
        refresh = nil
    }

    /// Reads again. When the browser window it speaks for has closed, the Task Manager closes too.
    func read() {
        guard let model else {
            stop()
            rows = []
            TaskManagerWindowController.shared.close()
            return
        }
        rows = model.taskManagerRows(of: model.session, with: &manager)
        selection.formIntersection(rows.map(\.id))
    }

    /// Runs a command on the tabs one after another, in sidebar order, then reads again. Only the
    /// last problem shows, so five tabs don't stack five toasts.
    func run(_ id: CommandID, on tabs: Set<Tab.ID>) {
        guard let model else { return }
        let order = model.session.tabs.tabs.map(\.id).filter { tabs.contains($0) }
        Task { [weak self] in
            var problem: (any Error)?
            for tab in order {
                do {
                    _ = try await model.run(CommandInvocation(id, ["id": .string(tab.uuidString)]))
                } catch is CancellationError {
                    return
                } catch {
                    problem = error
                }
            }
            if let problem { model.showToast(BrowserModel.message(for: problem), symbol: "exclamationmark.triangle.fill") }
            self?.read()
        }
    }

    func show(_ tab: Tab.ID) {
        guard let model else { return }
        model.perform(CommandInvocation(.tabsSelect, ["id": .string(tab.uuidString)]))
        let window = NSApp.windows.first { ($0.windowController as? BrowserWindowController)?.model === model }
        window?.makeKeyAndOrderFront(nil)
    }
}

/// One task manager window for the app. It shows the profile of the browser window that opened it.
@MainActor
final class TaskManagerWindowController: NSWindowController, NSWindowDelegate {
    static let shared = TaskManagerWindowController()
    private let state = TaskManagerState()

    private init() {
        let controller = NSHostingController(rootView: TaskManagerView(state: state))
        controller.sizingOptions = []
        // Sleep and Close sit in the window's toolbar, as Activity Monitor's Stop does.
        controller.sceneBridgingOptions = [.toolbars]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "Task Manager")
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        window.toolbarStyle = .unified
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 420, height: 240)
        window.setContentSize(NSSize(width: 560, height: 440))
        window.center()
        window.setFrameAutosaveName("KoruTaskManager")
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func show(for model: BrowserModel) {
        state.model = model
        state.start()
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Nothing is read while the window is closed.
    func windowWillClose(_ notification: Notification) {
        state.stop()
    }
}

struct TaskManagerView: View {
    @Bindable var state: TaskManagerState

    var body: some View {
        VStack(spacing: 0) {
            Table(state.rows, selection: $state.selection) {
                TableColumn("Tab") { row in
                    HStack(spacing: 6) {
                        if row.isAsleep { Image(systemName: "moon.zzz").foregroundStyle(.secondary) }
                        Text(row.title).lineLimit(1)
                        if row.sharedWith > 0 {
                            Text("Shared with \(row.sharedWith)")
                                .font(.caption).foregroundStyle(.secondary)
                                .help(Text("These tabs share one web process, so they show the same numbers."))
                        }
                    }
                    .foregroundStyle(row.isAsleep ? .secondary : .primary)
                }
                TableColumn("Memory") { row in
                    Text(row.isAsleep ? String(localized: "Asleep") : TaskManager.memoryText(row.memoryBytes))
                        .monospacedDigit().foregroundStyle(.secondary)
                }
                .width(min: 70, ideal: 90, max: 120)
                TableColumn("CPU") { row in
                    Text(TaskManager.cpuText(row.cpuPercent)).monospacedDigit().foregroundStyle(.secondary)
                }
                .width(min: 50, ideal: 60, max: 90)
            }
            .contextMenu(forSelectionType: Tab.ID.self) { ids in
                Button("Sleep") { state.run(.tabsSleep, on: ids) }
                Button("Close") { state.run(.tabsClose, on: ids) }
            } primaryAction: { ids in
                if let id = ids.first { state.show(id) }
            }
            .onDeleteCommand { state.run(.tabsClose, on: state.selection) }
            Divider()
            Text("Double-click a tab to open it. Delete closes the selected tabs.")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { state.run(.tabsSleep, on: state.selection) } label: {
                    Label("Sleep", systemImage: "moon.zzz")
                }
                .disabled(!awakeSelected)
                .help("Sleep")
                Button { state.run(.tabsClose, on: state.selection) } label: {
                    Label("Close", systemImage: "xmark")
                }
                .disabled(state.selection.isEmpty)
                .help("Close")
            }
        }
    }

    private var awakeSelected: Bool {
        state.rows.contains { state.selection.contains($0.id) && !$0.isAsleep }
    }
}
