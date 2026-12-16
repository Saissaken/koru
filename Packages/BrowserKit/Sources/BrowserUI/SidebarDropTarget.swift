import BrowserCore
import CoreTransferable
import SwiftUI

/// Something dropped on the sidebar from a page, the Finder or another app.
private struct DroppedItem: Transferable {
    let item: SidebarDrop.Item

    static var transferRepresentation: some TransferRepresentation {
        // Links and files first, so a dragged link opens its page rather than searching its text.
        ProxyRepresentation(importing: { (url: URL) in DroppedItem(item: .url(url)) })
        ProxyRepresentation(importing: { (text: String) in DroppedItem(item: .text(text)) })
    }
}

extension View {
    /// Links, text and files dropped on the sidebar open in new tabs, like Arc. The sidebar
    /// lights up while something is over it, so you know letting go will work.
    func opensDroppedItems(_ model: BrowserModel) -> some View {
        modifier(OpensDroppedItems(model: model))
    }
}

private struct OpensDroppedItems: ViewModifier {
    let model: BrowserModel
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous)
                        .fill(Color.accentColor.opacity(0.08))
                        .overlay {
                            RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous)
                                .strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1.5)
                        }
                        .overlay {
                            Label("Open in New Tab", systemImage: "plus.rectangle.on.rectangle")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .floatingGlass(in: Capsule())
                        }
                        .padding(4)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .dropDestination(for: DroppedItem.self) { items, _ in
                let texts = SidebarDrop.openable(items.map(\.item))
                for text in texts {
                    model.perform(CommandInvocation(.tabsOpen, ["text": .string(text), "newTab": .boolean(true)]))
                }
                if !texts.isEmpty { Haptics.tap(.levelChange) }
                return !texts.isEmpty
            } isTargeted: { over in
                withAnimation(.snappy(duration: 0.15)) { targeted = over }
            }
    }
}
