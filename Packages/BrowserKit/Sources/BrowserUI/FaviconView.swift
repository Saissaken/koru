import BrowserCore
import SwiftUI
import WebEngine

/// A site's icon, or a quiet placeholder while it's unknown. The icon fades in when it arrives.
struct FaviconView: View {
    let url: URL?
    var size: CGFloat = 16
    /// False for private tabs: their icons never reach the disk.
    var keepsOnDisk = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let image = FaviconStore.shared.image(for: url, keepsOnDisk: keepsOnDisk)
        let blends = FaviconStore.shared.tone(for: url) == (colorScheme == .dark ? IconTone.dark : IconTone.light)
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .padding(blends ? size * 0.12 : 0)
                    // A black logo on the dark sidebar, or a white one on the light: on a small plate.
                    .background { if blends { colorScheme == .dark ? Color.white.opacity(0.88) : Color.black.opacity(0.72) } }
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
