import AppKit
import BrowserCore
import SwiftUI

/// Dragging a tab or a favorite anywhere in the sidebar: between the favorites, the pinned tabs,
/// their folders and the tabs below the line.
///
/// One drag for all of them. The sidebar draws itself as if the drop had already happened
/// (`SidebarContent.showing`), with an empty slot where the tab will be, and a card follows the
/// pointer over it. Letting go runs `tabs.place` and the card settles into that same slot.
/// `SidebarDragMap` (BrowserCore) turns the pointer into a place.
///
/// The gesture on a row only starts the drag. From there the window's events drive it, since the
/// row it started on goes away when the tab crosses into another group.
@MainActor
@Observable
final class SidebarDrag {
    /// The space the sidebar's parts are measured in, from its top left corner.
    static let space = "sidebar"

    struct Item: Equatable {
        /// The tab, the favorite when the drag started on one, or the folder.
        var id: SidebarMovable
        /// The row and the tile it can show as: a tab dragged to the favorites is a tile there. Nil for a folder.
        let tabID: Tab.ID?
        let favoriteID: Favorite.ID?
        let title: String
        let url: URL?
        let startsAsTile: Bool
    }

    /// What the drag needs from its sidebar.
    struct Context {
        let content: @MainActor () -> SidebarContent
        let title: @MainActor (SidebarMovable, SidebarContent) -> String
        /// One column of icons, or the favorites with the lists under them.
        let isIcons: Bool
        /// Made when a drag starts: turns the pointer, the middle of what it holds and the landing now
        /// into the next one. Nil when that can't be dragged.
        let map: @MainActor (SidebarMovable, SidebarContent) -> Map?
        /// Where something is when the sidebar shows `content`.
        let frame: @MainActor (SidebarMovable, SidebarContent) -> SidebarRect?
        /// A favorite's size.
        let tileSize: @MainActor () -> CGSize
        /// The list that scrolls under a landing, and the part of the sidebar it's in.
        let scroller: @MainActor (SidebarLanding, SidebarContent) -> Scroller?
        /// Whether something past the lists takes it at a point: the page, a window or a profile.
        let outside: @MainActor (Item, CGPoint) -> Outside?
        let drop: @MainActor (Item, SidebarLanding, Outside?) async -> Void
        /// The drag was cancelled: the page and the profiles forget it.
        let cancel: @MainActor (Item) -> Void
    }

    typealias Map = @MainActor (_ pointer: CGPoint, _ middle: Double, _ current: SidebarLanding) -> SidebarLanding

    struct Scroller {
        let rows: NSView?
        let top: Double
        let height: Double
    }

    enum Outside {
        /// Beside the page on screen: the tab also stays in the sidebar.
        case page
        case window, profile
    }

    /// What's being dragged, until its card has settled.
    private(set) var item: Item?
    private(set) var landing = SidebarLanding.home
    private(set) var pointer = CGPoint.zero
    /// Let go: the card is on its way to its place.
    private(set) var isSettling = false
    private(set) var settledFrame: SidebarRect?

    /// The sidebar itself, for turning window points into its own.
    @ObservationIgnored weak var sidebarView: NSView?
    /// The rows of each list, inside their scroll views.
    @ObservationIgnored weak var pinnedRows: NSView?
    @ObservationIgnored weak var tabRows: NSView?
    /// The favorites, the lists and the Archive together, in `space`, and the Archive's height.
    @ObservationIgnored var contentFrame = CGRect.zero
    #if DEBUG
    /// Where each row and tile really is, for the smoke test to compare with `SidebarGeometry`.
    /// One frame for each view drawing it: a row that changes lists fades out of one while it's in the other.
    @ObservationIgnored var measured: [SidebarMovable: [UUID: CGRect]] = [:]
    /// What happened since the last press, for the smoke test's messages.
    @ObservationIgnored var log: [String] = []
    /// Where the sidebar on screen says something is.
    @ObservationIgnored var expectedFrame: ((SidebarMovable, SidebarContent) -> SidebarRect?)?
    #endif

    @ObservationIgnored private var context: Context?
    @ObservationIgnored private var map: Map?
    @ObservationIgnored private var outside: Outside?
    /// From the pointer to the middle of the row or the tile it holds.
    @ObservationIgnored private var grab = CGSize.zero
    @ObservationIgnored private var monitor: Any?
    /// Where the last drag started. Its gesture can go on after the drag ended (Escape, or the
    /// button's own last event) and must not start another one.
    @ObservationIgnored private var spentStart: CGPoint?
    @ObservationIgnored private var scrolling: Task<Void, Never>?
    /// Bumped by each drag, so a card that finishes settling never ends a newer drag.
    @ObservationIgnored private var generation = 0

    // MARK: What the sidebar shows

    /// The row or tile is the empty slot.
    func isSlot(_ id: SidebarMovable) -> Bool {
        guard let item else { return false }
        switch id {
        case .tab(let id): return item.tabID == id || item.favoriteID == id
        case .folder(let name): return folderName == name
        }
    }

    /// What the folder being dragged is called where it shows now: moving it into another renames it.
    private var folderName: String? {
        guard case .folder(let name)? = item?.id else { return nil }
        guard case .place(let place) = landing else { return name }
        return place.name(of: name)
    }

    /// The card is only an icon: a favorite's tile, or anything on the sidebar as icons.
    var isIcon: Bool { isTile || context?.isIcons == true }

    /// The collapsed folder it would go in.
    var folderTarget: String? {
        guard case .folder(let place) = landing else { return nil }
        return place.folder
    }

    /// The sidebar as it will be after the drop.
    func showing(_ content: SidebarContent) -> SidebarContent {
        guard let item else { return content }
        return content.showing(landing, of: item.id)
    }

    /// Over the favorites, the card is a tile.
    var isTile: Bool {
        guard let item else { return false }
        return landing.place.map { $0.section == .favorites } ?? (item.startsAsTile && landing == .home)
    }

    /// The card's frame. Its middle sits on the pointer plus `offset`.
    var card: (size: CGSize, offset: CGSize) {
        if let frame = settledFrame {
            return (CGSize(width: frame.width, height: frame.height), CGSize(width: frame.midX - pointer.x, height: frame.midY - pointer.y))
        }
        if isIcon, let context {
            return (context.tileSize(), context.isIcons || item?.startsAsTile == true ? grab : .zero)
        }
        // A tile that becomes a row spreads across the sidebar, wherever it was taken from.
        let offset = item?.startsAsTile == true ? CGSize(width: contentFrame.midX - pointer.x, height: 0) : grab
        return (CGSize(width: contentFrame.width, height: SidebarMetrics.rowHeight), offset)
    }

    // MARK: The drag

    /// The gesture on a row or a tile moved. Starts the drag; the window's events do the rest.
    func start(_ id: SidebarMovable, from start: CGPoint, to point: CGPoint, context: Context) {
        #if DEBUG
        log.append("gesture at \(point)")
        #endif
        guard start != spentStart, item == nil || isSettling else { return }
        if isSettling { end() }
        let content = context.content()
        guard let map = context.map(id, content) else { return }
        generation += 1
        spentStart = start
        self.context = context
        self.map = map
        let frame = context.frame(id, content)
        grab = frame.map { CGSize(width: $0.midX - start.x, height: $0.midY - start.y) } ?? .zero
        pointer = point
        landing = .home
        item = Self.item(id, in: content, title: context.title(id, content))
        Haptics.tap(.generic)
        watchEvents()
        move(to: point)
    }

    private static func item(_ item: SidebarMovable, in content: SidebarContent, title: String) -> Item {
        guard case .tab(let id) = item else {
            return Item(id: item, tabID: nil, favoriteID: nil, title: title, url: nil, startsAsTile: false)
        }
        let favorite = content.favorite(id)
        return Item(
            id: .tab(favorite?.id ?? id),
            tabID: favorite.map { $0.tabID ?? SidebarContent.tabID(for: $0.id) } ?? id,
            favoriteID: favorite?.id ?? SidebarContent.favoriteID(for: id),
            title: title, url: favorite?.url ?? content.tabs.tab(id)?.url, startsAsTile: favorite != nil
        )
    }

    private func move(to point: CGPoint) {
        guard let item, let context, !isSettling else { return }
        pointer = point
        outside = context.outside(item, point)
        let next: SidebarLanding = switch outside {
        case .page: .home
        case .window, .profile: .away
        case nil: landing(at: point)
        }
        if next != landing {
            // A firmer tap when it crosses into another group, a light one at each new place.
            Haptics.tap(next.place?.section == landing.place?.section ? .alignment : .levelChange)
            withAnimation(Motion.resolved(Motion.standard)) { landing = next }
        }
        scrollNearEdges()
    }

    private func landing(at point: CGPoint) -> SidebarLanding {
        guard let item, let map else { return .home }
        // Well past the sidebar's side, over nothing that takes it: back where it was.
        guard point.x > -Self.sideReach, point.x < contentFrame.maxX + Self.sideReach else { return .home }
        return map(point, point.y + (item.startsAsTile && context?.isIcons != true ? 0 : grab.height), landing)
    }

    private static let sideReach: CGFloat = 48

    /// Lets go: the tab takes the place shown.
    func drop() {
        guard let item, let context, !isSettling else { return }
        stopWatching()
        isSettling = true
        Haptics.tap(.levelChange)
        let (landing, outside, current) = (landing, outside, generation)
        Task {
            await context.drop(item, landing, outside)
            guard generation == current else { return }
            // In another folder, it has another name.
            if outside == nil, case .folder(let name) = item.id, let new = landing.place?.name(of: name),
               context.content().tabs.folder(named: new) != nil { self.item?.id = .folder(new) }
            settle()
        }
    }

    /// Escape: the tab goes back where it was.
    func cancel() {
        guard let item, !isSettling else { return }
        stopWatching()
        isSettling = true
        context?.cancel(item)
        settle()
    }

    /// The card glides into the slot, which is where the sidebar really has the tab now.
    private func settle() {
        guard let item, let context else { return end() }
        let content = context.content().showing(.home, of: item.id)
        let current = generation
        let frame = context.frame(item.id, content) ?? item.tabID.flatMap { context.frame(.tab($0), content) }
        withAnimation(Motion.resolved(Motion.standard), completionCriteria: .logicallyComplete) {
            // The command has run, so the sidebar already shows this without the drag.
            landing = .home
            settledFrame = frame ?? SidebarRect(x: pointer.x - 20, y: pointer.y - 10, width: 40, height: 20)
        } completion: { [weak self] in
            guard let self, generation == current else { return }
            end()
        }
        // The card never outlives its landing, even if the animation is dropped (a hidden sidebar).
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if generation == current { end() }
        }
    }

    private func end() {
        #if DEBUG
        log.append("end")
        #endif
        stopWatching()
        generation += 1
        item = nil
        landing = .home
        isSettling = false
        settledFrame = nil
        context = nil
        map = nil
        outside = nil
    }

    // MARK: Events

    private func watchEvents() {
        stopWatching()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp, .keyDown, .scrollWheel]) { [weak self] event in
            let handled = MainActor.assumeIsolated { self?.handle(event) ?? false }
            return handled ? nil : event
        }
    }

    private func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        scrolling?.cancel()
        scrolling = nil
    }

    /// True: the event was the drag's alone.
    private func handle(_ event: NSEvent) -> Bool {
        switch event.type {
        case .leftMouseDragged:
            if let point = point(of: event) { move(to: point) }
        case .leftMouseUp:
            if let point = point(of: event) { move(to: point) }
            drop()
        case .keyDown where event.keyCode == Self.escapeKey:
            cancel()
            return true
        case .scrollWheel:
            // Scrolling with the tab in hand: other rows come under the pointer.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                move(to: pointer)
            }
        default:
            break
        }
        return false
    }

    /// The gesture ended, with its row still there. The window's event normally came first.
    func gestureEnded() {
        #if DEBUG
        log.append("gesture ended")
        #endif
        spentStart = nil
        drop()
    }

    private static let escapeKey: UInt16 = 53

    private func point(of event: NSEvent) -> CGPoint? {
        guard let sidebarView, let window = sidebarView.window else { return nil }
        let inWindow = event.window === window ? event.locationInWindow : window.convertPoint(fromScreen: NSEvent.mouseLocation)
        return sidebarView.convert(inWindow, from: nil)
    }

    // MARK: Scrolling

    /// How far a list is scrolled.
    static func scrollOffset(of rows: NSView?) -> Double {
        guard let rows, let clip = rows.enclosingScrollView?.contentView else { return 0 }
        return max(0, clip.bounds.minY - clip.convert(rows.bounds, from: rows).minY)
    }

    /// Holding the tab at the top or bottom of a list that goes on scrolls it, faster near the edge.
    private func scrollNearEdges() {
        guard scrolling == nil, scrollStep() != nil else { return }
        scrolling = Task { [weak self] in
            while !Task.isCancelled, let self, let step = scrollStep() {
                step.clip.scroll(to: NSPoint(x: step.clip.bounds.minX, y: step.y))
                step.clip.enclosingScrollView?.reflectScrolledClipView(step.clip)
                move(to: pointer)
                try? await Task.sleep(for: .milliseconds(16))
            }
            if !Task.isCancelled { self?.scrolling = nil }
        }
    }

    private func scrollStep() -> (clip: NSClipView, y: Double)? {
        guard let item, let context, !isSettling, outside == nil,
              let list = context.scroller(landing, context.content().showing(landing, of: item.id)),
              let scroll = list.rows?.enclosingScrollView, let document = scroll.documentView else { return nil }
        let clip = scroll.contentView
        let above = list.top + Self.scrollEdge - pointer.y
        let below = pointer.y - (list.top + list.height - Self.scrollEdge)
        guard max(above, below) > 0 else { return nil }
        let speed = min(max(above, below) / 3, Self.scrollSpeed) * (above > below ? -1 : 1)
        let end = max(0, document.frame.height + scroll.contentInsets.bottom - clip.bounds.height)
        let y = min(max(clip.bounds.minY + speed, 0), end)
        return abs(y - clip.bounds.minY) < 0.5 ? nil : (clip, y)
    }

    private static let scrollEdge = 26.0
    /// Points a frame at most: about 20 rows a second.
    private static let scrollSpeed = 11.0
}

/// Reports the AppKit view behind a part of the sidebar. It takes no clicks.
struct SidebarAnchor: NSViewRepresentable {
    let found: @MainActor (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = AnchorView()
        found(view)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { found(view) }

    private final class AnchorView: NSView {
        // From the top, like SwiftUI.
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// What a row or a tile needs to start a drag.
struct SidebarDragSource {
    let drag: SidebarDrag
    let context: () -> SidebarDrag.Context
}

extension View {
    /// Lets a tab's row or a favorite's tile be dragged anywhere in the sidebar. While it is, an
    /// empty slot shows in its place. `move` takes it to an index of its group, for VoiceOver.
    func sidebarDraggable(_ id: UUID, in order: [UUID], radius: CGFloat, source: SidebarDragSource, move: @escaping (UUID, Int) -> Void) -> some View {
        modifier(SidebarDraggable(id: .tab(id), radius: radius, source: source)).modifier(MoveActions(id: id, order: order, move: move))
    }

    /// Lets a folder's header be dragged, with everything in it. Not while its name is edited:
    /// dragging selects text then.
    func sidebarDraggable(folder name: String, isRenaming: Bool, source: SidebarDragSource) -> some View {
        modifier(SidebarDraggable(id: .folder(name), radius: CornerRadius.small, source: source, isOn: !isRenaming))
    }

    /// The parts of a sidebar its drags need, around all of it: the space, the view behind it and the card.
    func hostsSidebarDrags(_ drag: SidebarDrag) -> some View {
        coordinateSpace(.named(SidebarDrag.space))
            .background { SidebarAnchor { drag.sidebarView = $0 } }
            .overlay { SidebarDragCard(drag: drag) }
    }
}

#if DEBUG
/// Where one view of a row or a tile was last, for the smoke test.
private final class MeasuredPlace {
    let view = UUID()
    var frame: CGRect?
}
#endif

private struct SidebarDraggable: ViewModifier {
    let id: SidebarMovable
    let radius: CGFloat
    let source: SidebarDragSource
    var isOn = true
    #if DEBUG
    @State private var place = MeasuredPlace()
    #endif

    func body(content: Content) -> some View {
        let drag = source.drag
        let isSlot = drag.isSlot(id)
        content
            .opacity(isSlot ? 0 : 1)
            .background { if isSlot { DropSlot(radius: radius).opacity(drag.settledFrame == nil ? 1 : 0) } }
            #if DEBUG
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(SidebarDrag.space)) } action: {
                place.frame = $0
                drag.measured[id, default: [:]][place.view] = $0
            }
            // Back in sight in the same place as before, its frame doesn't change.
            .onAppear { if let frame = place.frame { drag.measured[id, default: [:]][place.view] = frame } }
            .onDisappear { drag.measured[id]?[place.view] = nil }
            #endif
            .highPriorityGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .named(SidebarDrag.space))
                    .onChanged { drag.start(id, from: $0.startLocation, to: $0.location, context: source.context()) }
                    .onEnded { _ in drag.gestureEnded() },
                including: isOn ? .all : .subviews
            )
    }
}

/// The empty place a dragged tab will take.
private struct DropSlot: View {
    let radius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape
            .fill(Color.accentColor.opacity(0.18))
            .overlay { shape.strokeBorder(Color.accentColor.opacity(0.8), lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// What's under the pointer: a row over the lists, a tile over the favorites, an icon over icons.
struct SidebarDragCard: View {
    let drag: SidebarDrag
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        if let item = drag.item {
            let card = drag.card
            let settles = drag.settledFrame != nil
            let shape = RoundedRectangle(cornerRadius: drag.isIcon ? CornerRadius.tile : CornerRadius.row, style: .continuous)
            HStack(spacing: 8) {
                if case .folder = item.id {
                    Image(systemName: "folder.fill").font(.system(size: 12)).foregroundStyle(.secondary).frame(width: 16, height: 16)
                } else {
                    FaviconView(url: item.url, size: drag.isIcon ? 20 : 16)
                        .frame(width: drag.isIcon ? 20 : 16, height: drag.isIcon ? 20 : 16)
                }
                if !drag.isIcon {
                    Text(item.title).font(.system(size: 13)).lineLimit(1).truncationMode(.tail).transition(.opacity)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, drag.isIcon ? 0 : 8)
            .environment(\.layoutDirection, layoutDirection)
            .frame(width: card.size.width, height: card.size.height)
            .background {
                // Lifted, it's glass over the rows; in its place, it's the row itself.
                Color.clear.floatingGlass(in: shape)
                    .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                    .opacity(settles ? 0 : 1)
            }
            // Gone to a folder, a profile or another window: it shrinks away.
            .opacity(settles && card.size.width <= 40 ? 0 : drag.landing == .away ? 0.75 : 1)
            .offset(card.offset)
            .motion(Motion.quick, value: drag.isIcon)
            .position(drag.pointer)
            // The card is always under the pointer; only its shape and its landing are animated.
            .animation(nil, value: drag.pointer)
            // Points here count from the left, as the window's do.
            .environment(\.layoutDirection, .leftToRight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
