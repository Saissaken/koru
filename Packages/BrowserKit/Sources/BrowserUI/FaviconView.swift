import SwiftUI
import WebEngine

/// A site's icon, or a quiet placeholder while it's unknown. The icon fades in when it arrives.
struct FaviconView: View {
    let url: URL?
    var size: CGFloat = 16
    /// False for private tabs: their icons never reach the disk.
    var keepsOnDisk = true

    var body: some View {
        let image = FaviconStore.shared.image(for: url, keepsOnDisk: keepsOnDisk)
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                    .transition(.opacity)
            } else {
                Image(systemName: "globe")
                    .font(.system(size: size * 0.75))
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .motion(Motion.quick, value: image != nil)
    }
}
