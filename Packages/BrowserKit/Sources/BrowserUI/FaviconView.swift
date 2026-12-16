import SwiftUI
import WebEngine

/// A site's icon, or a quiet placeholder while it's unknown.
struct FaviconView: View {
    let url: URL?
    var size: CGFloat = 16

    var body: some View {
        if let image = FaviconStore.shared.image(for: url) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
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
