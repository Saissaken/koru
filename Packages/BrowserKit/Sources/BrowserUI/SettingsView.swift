import BrowserCore
import FeatureKit
import SwiftUI
import WebEngine

/// Which pane Settings shows and what its search field holds. Kept by the window so
/// `settings.open` can jump to a pane while the window is open.
@MainActor @Observable
final class SettingsNavigation {
    var pane: SettingsPane? = .general {
        didSet {
            guard pane != oldValue, !isMovingThroughHistory, let oldValue else { return }
            backStack.append(oldValue)
            forwardStack.removeAll()
        }
    }
    var query = ""
    /// Panes visited before and after the current one, for the toolbar's back and forward buttons.
    private(set) var backStack: [SettingsPane] = []
    private(set) var forwardStack: [SettingsPane] = []
    private var isMovingThroughHistory = false

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        if let pane { forwardStack.append(pane) }
        move(to: previous)
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let pane { backStack.append(pane) }
        move(to: next)
    }

    private func move(to pane: SettingsPane) {
        isMovingThroughHistory = true
        query = ""
        self.pane = pane
        isMovingThroughHistory = false
    }
}

/// Settings laid out like System Settings: searchable sidebar of panes, scrolling grouped form.
struct SettingsView: View {
    @Bindable var model: BrowserModel
    @Bindable var navigation: SettingsNavigation

    private var panes: [SettingsPane] {
        SettingsPane.matching(navigation.query, titles: Dictionary(uniqueKeysWithValues: SettingsPane.allCases.map { ($0, $0.title) }))
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $navigation.pane) {
                ForEach(panes) { pane in
                    Label {
                        Text(pane.sidebarTitle)
                    } icon: {
                        SettingsPaneIcon(pane: pane, size: 22)
                    }
                    .tag(pane)
                }
            }
            .searchable(text: $navigation.query, placement: .sidebar, prompt: Text("Search"))
            .onChange(of: navigation.query) {
                let visible = panes
                if let pane = navigation.pane, visible.contains(pane) { return }
                navigation.pane = visible.first
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 280)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                if let pane = navigation.pane {
                    SettingsPaneView(model: model, pane: pane)
                        .navigationTitle(pane.title)
                } else {
                    ContentUnavailableView.search(text: navigation.query)
                }
            }
            .toolbar {
                // Back and forward through visited panes, as in System Settings.
                ToolbarItemGroup(placement: .navigation) {
                    Button { navigation.goBack() } label: { Label("Back", systemImage: "chevron.backward") }
                        .disabled(!navigation.canGoBack)
                        .keyboardShortcut("[", modifiers: .command)
                        .help("Back")
                    Button { navigation.goForward() } label: { Label("Forward", systemImage: "chevron.forward") }
                        .disabled(!navigation.canGoForward)
                        .keyboardShortcut("]", modifiers: .command)
                        .help("Forward")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }
}

/// The white symbol on a colored rounded square, as in System Settings.
private struct SettingsPaneIcon: View {
    let pane: SettingsPane
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
        shape
            .fill(pane.color.gradient)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: pane.symbol)
                    .font(.system(size: size * 0.52, weight: .medium))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.15), radius: size * 0.02, y: size * 0.01)
            }
            // A thin light edge, as on the icons in System Settings.
            .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: max(0.5, size / 64)))
            .accessibilityHidden(true)
    }
}

private struct SettingsPaneView: View {
    @Bindable var model: BrowserModel
    let pane: SettingsPane
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        Form {
            Section {
                // The pane's header card: big icon, title and one line on what it's for.
                VStack(spacing: 6) {
                    SettingsPaneIcon(pane: pane, size: 64)
                        .padding(.bottom, 4)
                    Text(pane.title)
                        .font(.title.bold())
                    Text(pane.summary)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .padding(.horizontal, 8)
            }
            content
            // Sections features add to this pane (AR-10). The Extensions pane shows its feature
            // in `content`, with what to say when it's off.
            if pane != .extensions {
                ForEach(model.features.filter { $0.settingsPane == pane && model.isEnabled($0) }, id: \.id) { feature in
                    feature.settingsView()
                }
            }
        }
        .formStyle(.grouped)
        .id(pane)
    }

    @ViewBuilder private var content: some View {
        switch pane {
        case .general:
            Section {
                Picker("Search engine", selection: Binding(
                    get: { model.settings.searchEngine },
                    set: { model.perform(CommandInvocation(.settingsSearchEngine, ["engine": .string($0.id)])) }
                )) {
                    ForEach(SearchEngine.builtIn) { engine in
                        Text(engine.name).tag(engine)
                    }
                }
            } footer: {
                Footer("Used when what you type in the command bar isn't an address.")
            }
            SearchShortcutsSection(model: model)
            NaturalLanguageSection(model: model)
            Section {
                if model.isDefaultBrowser {
                    Label("Koru is your default browser", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        Text("Koru isn't your default browser")
                        Spacer()
                        Button("Make Default") { model.perform(CommandInvocation(.appMakeDefaultBrowser)) }
                    }
                }
            } footer: {
                Footer("Links from other apps open in your default browser. Also ⌘T \"Make Koru the Default Browser\".")
            }
            BrowserIdentitySection(model: model)
            DownloadSettingsSection(model: model)

            Section {
                Toggle("Swipe between pages", isOn: Binding(
                    get: { model.settings.swipesBetweenPages },
                    set: { model.perform(CommandInvocation(.settingsSwipeNavigation, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("Swipe left or right with two fingers on the trackpad to go back or forward.")
            }
            Section {
                Toggle("Try HTTPS first for http:// addresses", isOn: Binding(
                    get: { model.settings.upgradesToHTTPS },
                    set: { model.perform(CommandInvocation(.settingsHTTPSUpgrade, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("If a site has no secure connection, Koru asks before loading it over HTTP.")
            }
            Section {
                Toggle("Handoff to iPhone and iPad", isOn: Binding(
                    get: { model.settings.handsOffPages },
                    set: { model.perform(CommandInvocation(.settingsHandoff, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("The tab in front shows up on your iPhone and iPad, to open there. Private windows never do.")
            }
            Section {
                Toggle("Ask before quitting", isOn: Binding(
                    get: { model.settings.confirmsQuit },
                    set: { model.perform(CommandInvocation(.settingsConfirmQuit, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("⌘Q asks first, so a slip doesn't close Koru. Quitting from the Dock or for an update never asks.")
            }
            Section {
                Toggle("Search by meaning", isOn: Binding(
                    get: { model.settings.searchesByMeaning },
                    set: { model.perform(CommandInvocation(.searchMeaning, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("⌘T also finds pages by what they're about, not just their words. Koru reads the pages you visit and keeps an index on this Mac, built while it's plugged in or idle. Turning it off deletes the index.")
            }
            Section {
                LabeledContent("Start over") {
                    Button("Reset Koru…", role: .destructive) { model.perform(CommandInvocation(.appReset)) }
                }
            } footer: {
                Footer("Deletes every profile, tab, sign-in, extension and setting, and opens Koru like a new install. Asks first. Downloaded files stay.")
            }
        case .appearance:
            Section {
                Picker("Sidebar position", selection: Binding(
                    get: { model.settings.sidebarPosition },
                    set: { if $0 != model.settings.sidebarPosition { model.perform(CommandInvocation(.sidebarSwitchSide)) } }
                )) {
                    // The segments mirror in a right-to-left language, so each says the side it puts the sidebar on.
                    ForEach(SidebarPosition.allCases, id: \.self) { position in
                        Text(position.side(in: ReadingDirection(layoutDirection)).name).tag(position)
                    }
                }
                .pickerStyle(.segmented)
                Toggle("Show sidebar", isOn: Binding(
                    get: { model.settings.isSidebarVisible },
                    set: { if $0 != model.settings.isSidebarVisible { model.perform(CommandInvocation(.sidebarToggle)) } }
                ))
            } footer: {
                Footer("Show or hide it any time with ⌘S.")
            }
            Section {
                Toggle("Sidebar in the page's color", isOn: Binding(
                    get: { model.settings.sidebarUsesPageColor },
                    set: { model.perform(CommandInvocation(.settingsSidebarPageColor, ["enabled": .boolean($0)])) }
                ))
            } footer: {
                Footer("The sidebar takes the color the page in front asks for, when it names one. Otherwise, and in private windows, it shows the profile's color.")
            }
        case .shortcuts:
            ShortcutsSettings(model: model)
        case .profiles:
            Section {
                ForEach(model.profiles.profiles) { profile in
                    ProfileSettingsRow(model: model, profile: profile)
                }
            } footer: {
                Footer("Each profile has its own sign-ins, cookies and tabs. Switch with ⌃1, ⌃2…")
            }
            Section {
                HStack {
                    Spacer()
                    Button("New Profile") { model.perform(CommandInvocation(.profilesNew)) }
                    Button("Export…") { model.perform(CommandInvocation(.profilesExport)) }
                    Button("Import…") { model.perform(CommandInvocation(.profilesImport)) }
                }
            }
            ProfileProxySection(model: model)
            SiteRulesSection(model: model)
            AppRulesSection(model: model)
        case .performance:
            Section {
                Picker("Put unused tabs to sleep", selection: Binding(
                    get: { model.settings.hibernateAfterMinutes },
                    set: { model.perform(CommandInvocation(.settingsHibernation, ["minutes": .integer($0)])) }
                )) {
                    ForEach(Hibernation.choices, id: \.self) { minutes in
                        Text(minutes == 0 ? String(localized: "Never") : String(localized: "After \(minutes) minutes")).tag(minutes)
                    }
                }
            } footer: {
                Footer("A sleeping tab frees its memory and reloads when you open it. Tabs playing sound or using the camera stay awake.")
            }
            Section {
                Picker("Archive unused tabs", selection: Binding(
                    get: { model.settings.archiveAfter },
                    set: { model.perform(CommandInvocation(.settingsArchiveAfter, ["after": .string($0.rawValue)])) }
                )) {
                    Text("Never").tag(ArchiveAfter.never)
                    Text("After 12 hours").tag(ArchiveAfter.twelveHours)
                    Text("After a day").tag(ArchiveAfter.day)
                    Text("After a week").tag(ArchiveAfter.week)
                }
            } footer: {
                Footer("An archived tab closes and waits at the bottom of the sidebar for 30 days. ⌘T still finds it. Favorites and tabs playing sound are never archived.")
            }
        case .features:
            Section {
                if model.features.isEmpty {
                    Text("No optional features in this build.").foregroundStyle(.secondary)
                }
                ForEach(model.features, id: \.id) { feature in
                    Toggle(isOn: Binding(
                        get: { model.isEnabled(feature) },
                        set: { model.perform(CommandInvocation(.featuresToggle, ["feature": .string(feature.id), "enabled": .boolean($0)])) }
                    )) {
                        Text(feature.displayName)
                        Text(feature.summary)
                    }
                    ForEach(feature.settingsToggles) { toggle in
                        FeatureToggleRow(model: model, toggle: toggle)
                            .padding(.leading, 20)
                            .disabled(!model.isEnabled(feature))
                    }
                }
            } footer: {
                Footer("Changes apply to pages you load next.")
            }
        case .websites:
            WebsitesSettingsSection(model: model)
            WebsiteDataSection(model: model)
            WatchedPagesSection(model: model)
        case .privacy:
            Section {
                Toggle("Protect from fingerprinting", isOn: Binding(
                    get: { model.settings.protectsFromFingerprinting },
                    set: { model.perform(CommandInvocation(.settingsFingerprintingProtection, ["enabled": .boolean($0)])) }
                ))
                .disabled(!WebEngine.offersFingerprintingProtection)
            } footer: {
                if WebEngine.offersFingerprintingProtection {
                    Footer("Adds noise to what sites read to tell your Mac apart, like Safari's private browsing. Some sites may break, like drawing apps, captchas and sign-ins: turn it off if one misbehaves. Applies to pages you load next.")
                } else {
                    Footer("This version of macOS doesn't offer fingerprinting protection.")
                }
            }
            ProfileLockSection(model: model)
            CrashReportsSection(model: model)
        case .extensions:
            let providers = model.features.filter { $0.settingsPane == .extensions }
            if providers.isEmpty {
                Section { Text("Extensions aren't part of this build.").foregroundStyle(.secondary) }
            }
            ForEach(providers, id: \.id) { feature in
                if model.isEnabled(feature) {
                    feature.settingsView()
                } else {
                    Section {
                        Button("Turn On Extensions") { model.setEnabled(feature, true) }
                    } footer: {
                        Footer("Extensions are off in Settings › Features.")
                    }
                }
            }
        case .agents:
            AgentSettingsSection(model: model)
            SharedSignInsSection(model: model)
        case .updates:
            Section {
                Picker("Channel", selection: Binding(
                    get: { model.settings.updateChannel },
                    set: { model.perform(CommandInvocation(.updatesChannel, ["channel": .string($0.rawValue)])) }
                )) {
                    Text("Stable").tag(UpdateChannel.stable)
                    Text("Nightly").tag(UpdateChannel.nightly)
                }
                LabeledContent("Version") {
                    HStack(spacing: 12) {
                        Text(Self.version)
                            .textSelection(.enabled)
                        Button("Check for Updates") { model.perform(CommandInvocation(.updatesCheck)) }
                    }
                }
                if let previous = AppRollback.goBackVersion {
                    LabeledContent("Previous Version") {
                        Button("Go Back to Koru \(previous)") { model.perform(CommandInvocation(.updatesRollback)) }
                    }
                }
            } footer: {
                Footer("Nightly gets every build. Stable gets builds we've tested.")
            }
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String
        // Releases have one number. Older ones had a version and a build.
        guard let build, build != short else { return short }
        return "\(short) (\(build))"
    }
}

/// The minus button that removes one row of a list in Settings, the same in every pane.
struct RemoveRowButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "minus.circle.fill")
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
        .accessibilityLabel(Text(title))
        .help(Text(title))
    }
}

/// The note under a section of Settings, in small gray text.
struct Footer: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}
