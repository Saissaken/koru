import BrowserCore
import SwiftUI

/// A card at the bottom of the sidebar that offers to bring everything over from Arc (or
/// Chrome, Safari) until you do it or close it. The same imports are in ⌘T and for agents.
struct ImportCard: View {
    let model: BrowserModel

    var body: some View {
        let offer = model.importOffer
        if let first = offer.first { card(first, others: Array(offer.dropFirst())) }
    }

    private func card(_ main: ImportSourceInfo, others: [ImportSourceInfo]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Bring Your Tabs to Koru", systemImage: "square.and.arrow.down")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Button { model.dismissImportOffer() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
                .accessibilityLabel("Close")
            }
            Text(message(main))
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if model.isImporting {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Importing…").font(.system(size: 12))
                }
            } else {
                Button("Import from \(main.source.displayName)") { model.importFromCard(main.source) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                if !others.isEmpty {
                    HStack(spacing: 10) {
                        ForEach(others, id: \.source) { other in
                            Button(other.source.displayName) { model.importFromCard(other.source) }
                                .buttonStyle(.link)
                                .font(.system(size: 12))
                        }
                    }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floatingGlass(in: RoundedRectangle(cornerRadius: CornerRadius.card, style: .continuous))
        .transition(.card(from: .bottom))
    }

    private func message(_ info: ImportSourceInfo) -> String {
        switch info.source {
        case .arc:
            String(localized: "Arc is shutting down. Bring over your spaces, pinned tabs and folders, favorites, history and sign-ins. macOS asks once to let Koru read Arc's sign-ins.")
        case .chrome:
            String(localized: "Bring over your Chrome profiles with their history, bookmarks and sign-ins.")
        case .safari:
            String(localized: "Bring over Safari's history, bookmarks and sign-ins. Koru needs Full Disk Access for this.")
        }
    }
}

/// The name of a folder of tabs in the sidebar, like "Projects / Docs", above its first tab.
struct TabFolderHeader: View {
    let title: String

    var body: some View {
        Label(title, systemImage: "folder")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
