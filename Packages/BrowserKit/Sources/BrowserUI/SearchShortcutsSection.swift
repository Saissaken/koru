import BrowserCore
import SwiftUI

/// Settings › General: the search shortcuts ⌘T knows, like "yt" for YouTube, and a form to add one.
/// Everything goes through `searchShortcuts.add` and `searchShortcuts.remove`.
struct SearchShortcutsSection: View {
    let model: BrowserModel
    @State private var keyword = ""
    @State private var name = ""
    @State private var address = ""
    @State private var problem: String?

    var body: some View {
        Section {
            ForEach(model.settings.searchShortcuts.all) { shortcut in
                HStack {
                    Text(shortcut.keyword)
                        .font(.body.monospaced())
                        .frame(minWidth: 56, alignment: .leading)
                    Text(shortcut.name)
                    Spacer()
                    Button("Edit") { edit(shortcut) }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Edit \(shortcut.name)"))
                    RemoveRowButton(title: String(localized: "Remove Search Shortcut \(shortcut.keyword) (\(shortcut.name))")) {
                        model.perform(CommandInvocation(.searchShortcutsRemove, ["keyword": .string(shortcut.keyword)]))
                    }
                }
                .accessibilityElement(children: .combine)
            }
            TextField("Keyword", text: $keyword, prompt: Text("yt"))
            TextField("Name", text: $name, prompt: Text("YouTube"))
            TextField("Search address", text: $address, prompt: Text("https://www.youtube.com/results?search_query=%s"))
                .onSubmit(add)
            HStack {
                if let problem {
                    Text(problem)
                        .foregroundStyle(.red)
                        .font(.footnote)
                }
                Spacer()
                Button("Add Shortcut", action: add)
                    .disabled(keyword.trimmingCharacters(in: .whitespaces).isEmpty || address.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Search shortcuts")
        } footer: {
            Text("Type a keyword, a space and a search in \(model.commandBarKeys): “yt cats” searches YouTube. In the address, %s is where the search goes. A keyword you already have changes that shortcut.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func edit(_ shortcut: SearchShortcut) {
        keyword = shortcut.keyword
        name = shortcut.name
        address = shortcut.template
        problem = nil
    }

    private func add() {
        Task {
            do {
                _ = try await model.run(CommandInvocation(.searchShortcutsAdd, [
                    "keyword": .string(keyword), "name": .string(name), "url": .string(address),
                ]))
                keyword = ""
                name = ""
                address = ""
                problem = nil
            } catch {
                problem = String(describing: error)
            }
        }
    }
}
