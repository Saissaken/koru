import SwiftUI
import WebEngine

/// A site's icon, or a quiet placeholder while it's unknown.
struct FaviconView: View {
    let url: URL?
    var size: CGFloat = 16
    /// False for private tabs: their icons never reach the disk.
    var keepsOnDisk = true

    var body: some View {
        if let image = FaviconStore.shared.image(for: url, keepsOnDisk: keepsOnDisk) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        } else {
            Image(systemName: "globe")
                .font(.system(size: size * 0.75))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }
}
