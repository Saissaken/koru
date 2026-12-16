import BrowserCore
import SwiftUI

/// Shows the host of the page; on focus, the full address to edit. Enter opens it or searches.
struct AddressField: View {
    let model: BrowserModel
    @State private var text = ""
    @FocusState private var focused: Bool

    private var currentURL: URL? { model.tabs.selected?.url }

    var body: some View {
        TextField("Search or enter address", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .focused($focused)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.primary.opacity(focused ? 0.1 : 0.05)))
            .onSubmit {
                model.go(to: text)
                focused = false
            }
            .onExitCommand { focused = false; text = display(currentURL) }
            .onChange(of: focused) { _, isFocused in
                text = isFocused ? (currentURL?.absoluteString ?? "") : display(currentURL)
            }
            .onChange(of: currentURL) { _, url in
                if !focused { text = display(url) }
            }
            .onChange(of: model.addressFocusRequest) { _, _ in
                focused = true
                text = currentURL?.absoluteString ?? ""
            }
            .onAppear { text = display(currentURL) }
    }

    private func display(_ url: URL?) -> String {
        guard let url else { return "" }
        guard let host = url.host else { return url.absoluteString }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
