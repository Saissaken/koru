import AppKit
import BrowserCore
import FeatureKit
import SwiftUI

/// The welcome tour, over the whole window: a glass card on a slow wash of Koru's greens.
/// Six short pages: what Koru is, ⌘T, the sidebar, calmer pages, agents, and a last choice.
/// Return goes on, Escape skips. Every choice is a setting you can change later.
struct OnboardingOverlay: View {
    let model: BrowserModel

    var body: some View {
        ZStack {
            if let step = model.onboarding {
                OnboardingBackdrop()
                    .transition(.opacity)
                OnboardingCard(model: model, step: step)
                    .transition(Motion.reducesMotion ? .opacity : .scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .motion(Motion.panel, value: model.onboarding != nil)
    }
}

/// A blurred window with two soft brand-colored lights drifting behind the card.
/// The drift is a Core Animation loop: nothing runs on the CPU, and it stops with Reduce Motion.
private struct OnboardingBackdrop: View {
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Circle()
                .fill(BrandColor.savia.opacity(0.35))
                .frame(width: 520, height: 520)
                .blur(radius: 120)
                .offset(x: drift ? -180 : -60, y: drift ? -120 : -200)
            Circle()
                .fill(BrandColor.brote.opacity(0.28))
                .frame(width: 460, height: 460)
                .blur(radius: 120)
                .offset(x: drift ? 200 : 90, y: drift ? 160 : 230)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
    }
}

private struct OnboardingCard: View {
    let model: BrowserModel
    let step: OnboardingStep
    /// Which way the last move went, so pages slide the way you're going.
    @State private var forward = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip") { model.finishOnboarding() }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                    .opacity(step == .ready ? 0 : 1)
            }
            .padding([.top, .horizontal], 18)

            ZStack {
                page
                    .id(step)
                    .transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            footer
        }
        .frame(width: 600, height: 540)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.floatingPanel, style: .continuous))
        // The tour is a brand moment: buttons, switches and selection in Koru's green.
        .tint(BrandColor.action(for: colorScheme))
        .motion(Motion.standard, value: step)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Welcome to Koru")
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: WelcomePage()
        case .bringTabs: BringTabsPage(model: model)
        case .commandBar: CommandBarPage(keys: model.shortcutSymbols(for: .tabsNew) ?? "⌘T")
        case .sidebar: SidebarPage(model: model)
        case .calm: CalmPage(model: model)
        case .agents: AgentsPage()
        case .ready: ReadyPage(model: model, keys: model.shortcutSymbols(for: .tabsNew) ?? "⌘T")
        }
    }

    private var pageTransition: AnyTransition {
        if Motion.reducesMotion { return .opacity }
        return .asymmetric(insertion: .offset(x: forward ? 60 : -60).combined(with: .opacity),
                           removal: .offset(x: forward ? -60 : 60).combined(with: .opacity))
    }

    private var footer: some View {
        HStack {
            Button("Back") { go(-1) }
                .buttonStyle(.borderless)
                .opacity(step == .welcome ? 0 : 1)
                .disabled(step == .welcome)
            Spacer()
            PageDots(steps: model.onboardingSteps, current: step)
            Spacer()
            Button(step == .ready ? "Start Browsing" : "Continue") { go(1) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 24)
    }

    private func go(_ step: Int) {
        forward = step > 0
        model.moveOnboarding(by: step)
    }
}

/// Where you are in the tour: the current page's dot stretches into a short bar.
private struct PageDots: View {
    let steps: [OnboardingStep]
    let current: OnboardingStep
    @Namespace private var dot

    var body: some View {
        HStack(spacing: 6) {
            ForEach(steps, id: \.self) { step in
                ZStack {
                    Capsule().fill(.primary.opacity(0.18)).frame(width: 6, height: 6)
                    if step == current {
                        Capsule().fill(.tint).frame(width: 18, height: 6)
                            .matchedGeometryEffect(id: "current", in: dot)
                    }
                }
                .frame(width: step == current ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Page \((steps.firstIndex(of: current) ?? 0) + 1) of \(steps.count)")
    }
}

// MARK: Pages

/// A page's title and line, the same on every page.
private struct TourText: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(.title, design: .default, weight: .bold))
                .multilineTextAlignment(.center)
            Text(message)
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)
        }
    }
}

/// The mark unfolds, then the name and the line arrive one after the other.
private struct WelcomePage: View {
    @State private var unfolded: CGFloat = 0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 28) {
            KoruMark(progress: unfolded, size: 120)
                .scaleEffect(shown ? 1 : 0.86)
            VStack(spacing: 8) {
                Text("Welcome to Koru")
                    .font(.system(size: 34, weight: .bold))
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 8)
                Text("A quiet browser for Mac.")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .opacity(unfolded == 1 ? 1 : 0)
                    .offset(y: unfolded == 1 ? 0 : 8)
            }
        }
        .onAppear {
            if reduceMotion { unfolded = 1; shown = true; return }
            withAnimation(.spring(duration: 0.6, bounce: 0.2)) { shown = true }
            withAnimation(.easeInOut(duration: 1.3).delay(0.15)) { unfolded = 1 }
        }
    }
}

/// Another browser on this Mac: bring its tabs, spaces, history and sign-ins in one click.
/// Shown only when one was found. The same imports are in ⌘T, and the sidebar card stays.
private struct BringTabsPage: View {
    let model: BrowserModel

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 50, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [BrandColor.iconTop, BrandColor.iconBottom],
                                                startPoint: .top, endPoint: .bottom))
                .symbolEffect(.pulse, isActive: model.isImporting)
                .frame(height: 70)
                .accessibilityHidden(true)
            TourText(title: "Bring your tabs",
                     message: "Spaces, pinned tabs, favorites, history and sign-ins come over as they are. Nothing leaves your Mac.")
            if model.isImporting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Importing…").foregroundStyle(.secondary)
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 12) {
                    // Room for four; ⌘T imports from the rest.
                    ForEach(Array(model.importOffer.prefix(4).enumerated()), id: \.element.source) { index, offer in
                        if index == 0 {
                            Button("Import from \(offer.source.displayName)") { model.importFromCard(offer.source) }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                        } else {
                            Button(offer.source.displayName) { model.importFromCard(offer.source) }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: model.isImporting)
    }
}

/// A small ⌘T that types by itself, so the idea lands without reading.
private struct CommandBarPage: View {
    let keys: String
    @State private var typed = ""
    @State private var example = 0
    private static let examples: [(text: String, symbol: String, title: LocalizedStringKey)] = [
        ("github.com", "globe", "Open github.com"),
        ("split", "rectangle.split.2x1", "Split View"),
        ("dark", "moon", "Turn Dark Pages On or Off"),
        ("swift concurrency", "magnifyingglass", "Search the web"),
    ]

    var body: some View {
        VStack(spacing: 30) {
            TourText(title: "One key for everything",
                     message: "Press \(keys) to open a page, search, find a tab, or run any command. Everything Koru does is in there.")
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    Text(typed.isEmpty ? " " : typed)
                        .font(.system(size: 17))
                        .contentTransition(.interpolate)
                    Rectangle().fill(.tint).frame(width: 2, height: 20)
                    Spacer()
                    Text(keys).font(.callout).foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                Divider().opacity(0.5)
                let current = Self.examples[example]
                HStack(spacing: 10) {
                    Image(systemName: current.symbol).frame(width: 20)
                    Text(current.title)
                    Spacer()
                    Text("↩").foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .background(RoundedRectangle(cornerRadius: CornerRadius.row, style: .continuous).fill(.primary.opacity(0.08)))
                .padding(8)
                .id(example)
                .transition(.opacity.combined(with: .offset(y: 4)))
            }
            .frame(width: 420)
            .background(RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous).fill(.background.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous).strokeBorder(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
            .motion(Motion.quick, value: example)
            .accessibilityHidden(true)
        }
        .task { await type() }
    }

    /// Types each example a letter at a time, holds it, and moves on. Stops when the page goes.
    private func type() async {
        while !Task.isCancelled {
            let text = Self.examples[example].text
            for count in 0...text.count {
                typed = String(text.prefix(count))
                try? await Task.sleep(for: .milliseconds(55))
            }
            try? await Task.sleep(for: .seconds(1.4))
            if Task.isCancelled { return }
            example = (example + 1) % Self.examples.count
            typed = ""
        }
    }
}

/// Left or right: two little windows to pick from. The choice applies at once, behind the card.
private struct SidebarPage: View {
    @Bindable var model: BrowserModel

    var body: some View {
        VStack(spacing: 30) {
            TourText(title: "Your tabs, on the side",
                     message: "Tabs live in the sidebar, so the page gets the whole window. Pick a side.")
            HStack(spacing: 20) {
                ForEach([SidebarPosition.leading, .trailing], id: \.self) { side in
                    SidePreview(side: side, isSelected: model.settings.sidebarPosition == side) {
                        model.settings.sidebarPosition = side
                    }
                }
            }
            .motion(Motion.standard, value: model.settings.sidebarPosition)
            Label("Hide it with \(model.shortcutSymbols(for: .sidebarToggle) ?? "⌘S"). Push the pointer to the edge to peek.",
                  systemImage: "sidebar.left")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}

private struct SidePreview: View {
    let side: SidebarPosition
    let isSelected: Bool
    let choose: () -> Void
    @Environment(\.layoutDirection) private var layoutDirection

    /// Where `side` puts the sidebar on screen; the previews mirror in a right-to-left language.
    private var screenSide: ScreenSide { side.side(in: ReadingDirection(layoutDirection)) }

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    if side == .trailing { pageBlock }
                    VStack(spacing: 3) {
                        ForEach(0..<5, id: \.self) { row in
                            Capsule().fill(.primary.opacity(row == 1 ? 0.35 : 0.15)).frame(height: 5)
                        }
                        Spacer()
                    }
                    .padding(6)
                    .frame(width: 44)
                    if side == .leading { pageBlock }
                }
                .padding(4)
                .frame(width: 170, height: 106)
                .background(RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous).fill(.primary.opacity(0.06)))
                .overlay(
                    RoundedRectangle(cornerRadius: CornerRadius.tile, style: .continuous)
                        .strokeBorder(isSelected ? AnyShapeStyle(TintShapeStyle()) : AnyShapeStyle(Color.primary.opacity(0.1)), lineWidth: isSelected ? 2.5 : 1)
                )
                .scaleEffect(isSelected ? 1 : 0.97)
                Text(screenSide.name)
                    .font(.callout.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(screenSide == .left ? Text("Sidebar on the left") : Text("Sidebar on the right"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var pageBlock: some View {
        RoundedRectangle(cornerRadius: CornerRadius.small, style: .continuous).fill(.background.opacity(0.9))
            .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
    }
}

/// The features that make pages calmer, as switches. The rest live in Settings › Features: a tour
/// page that lists every feature runs past its card as the list grows.
private struct CalmPage: View {
    let model: BrowserModel

    /// In this order, with their icon and color. A feature not built in is left out.
    private static let shown: [(id: String, symbol: String, color: Color)] = [
        ("adblock", "hand.raised.fill", .red),
        ("cookie-banners", "checkmark.shield.fill", .orange),
        ("dark-pages", "moon.fill", .indigo),
        ("reader", "doc.plaintext.fill", .blue),
    ]

    private var rows: [(feature: any BrowserFeature, symbol: String, color: Color)] {
        Self.shown.compactMap { entry in
            model.features.first { $0.id == entry.id }.map { ($0, entry.symbol, entry.color) }
        }
    }

    var body: some View {
        VStack(spacing: 26) {
            TourText(title: "Calmer pages",
                     message: "Koru can quietly remove what gets between you and the page. Change these and more any time in Settings › Features.")
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.feature.id) { index, row in
                    if index > 0 { Divider().padding(.leading, 54) }
                    Toggle(isOn: Binding(get: { model.isEnabled(row.feature) }, set: { model.setEnabled(row.feature, $0) })) {
                        HStack(spacing: 12) {
                            Image(systemName: row.symbol)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 28, height: 28)
                                .background(RoundedRectangle(cornerRadius: 28 * 0.25, style: .continuous).fill(row.color.gradient))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.feature.displayName).font(.body.weight(.medium))
                                Text(row.feature.summary).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .toggleStyle(.switch)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 14)
                }
            }
            .frame(width: 460)
            .background(RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous).fill(.primary.opacity(0.05)))
        }
    }
}

/// What makes Koru different: agents work in the browser beside you.
private struct AgentsPage: View {
    @State private var working = false

    var body: some View {
        VStack(spacing: 30) {
            Image(systemName: "sparkles")
                .font(.system(size: 54, weight: .medium))
                .foregroundStyle(LinearGradient(colors: [BrandColor.savia, BrandColor.iconBottom],
                                                startPoint: .topLeading, endPoint: .bottomTrailing))
                .symbolEffect(.bounce, value: working)
                .frame(height: 80)
                .accessibilityHidden(true)
            TourText(title: "Built for agents",
                     message: "Claude, ChatGPT and other AI apps can browse for you in a profile of their own while you watch, pause or take over. Connect them in Settings › Agents.")
        }
        .task {
            try? await Task.sleep(for: .milliseconds(350))
            working.toggle()
        }
    }
}

/// The last choices, and the way back to this tour.
private struct ReadyPage: View {
    @Bindable var model: BrowserModel
    let keys: String
    /// macOS asks to confirm in its own dialog; the link goes away once you've been asked.
    @State private var askedForDefault = false

    var body: some View {
        VStack(spacing: 28) {
            KoruMark(size: 72)
            TourText(title: "You're all set",
                     message: "Pick a search engine and start. \"Welcome to Koru\" in \(keys) shows this tour again.")
            Picker("Search with", selection: $model.settings.searchEngine) {
                ForEach(SearchEngine.builtIn, id: \.id) { engine in
                    Text(engine.name).tag(engine)
                }
            }
            // Six engines don't fit as segments.
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(width: 200)
            if !model.isDefaultBrowser && !askedForDefault {
                Button("Make Koru Your Default Browser") {
                    askedForDefault = true
                    model.perform(CommandInvocation(.appMakeDefaultBrowser))
                }
                .buttonStyle(.link)
                .transition(.opacity)
            }
        }
        .motion(Motion.standard, value: askedForDefault)
    }
}
