import AppKit
import BrowserCore
import SwiftUI

/// A short confirmation at the top of the page, like "Link Copied". It fades by itself.
struct ToastView: View {
    let model: BrowserModel

    var body: some View {
        ZStack {
            if let toast = model.toast {
                Label(toast.text, systemImage: toast.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .floatingGlass(in: Capsule())
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .id(toast.id)
            }
        }
        .padding(4)
        .animation(.spring(duration: 0.3, bounce: 0.2), value: model.toast)
    }
}

/// A hosting view that clicks go through, for overlays that only show something.
final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension BrowserModel {
    /// Shows a short confirmation over the page for a moment.
    public func showToast(_ text: String, symbol: String = "checkmark.circle.fill") {
        toast = Toast(text: text, symbol: symbol)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
