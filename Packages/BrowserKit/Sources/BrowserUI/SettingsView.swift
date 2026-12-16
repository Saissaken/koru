import BrowserCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: BrowserModel

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Sidebar", selection: $model.settings.sidebarPosition) {
                    Text("Left").tag(SidebarPosition.leading)
                    Text("Right").tag(SidebarPosition.trailing)
                }
                .pickerStyle(.segmented)
                Toggle("Show sidebar", isOn: $model.settings.isSidebarVisible)
                Text("Toggle it any time with ⌘S.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Search") {
                Picker("Search engine", selection: $model.settings.searchEngine) {
                    ForEach(SearchEngine.builtIn) { engine in
                        Text(engine.name).tag(engine)
                    }
                }
            }
            Section("Updates") {
                Picker("Channel", selection: $model.settings.updateChannel) {
                    Text("Stable").tag(UpdateChannel.stable)
                    Text("Nightly").tag(UpdateChannel.nightly)
                }
                Text("Nightly builds come from every change. Stable ones are tested releases.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
final class SettingsWindowController: NSWindowController {
    init(model: BrowserModel) {
        let controller = NSHostingController(rootView: SettingsView(model: model))
        controller.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: controller)
        window.title = String(localized: "Settings")
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
