import BrowserCore
import SwiftUI
import WebEngine

/// A thin accent line along the top of the page while it loads, like Safari's.
/// It eases forward with the page's progress and fades when the page is done. Nothing draws while idle.
struct LoadingBar: View {
    static let height: CGFloat = 2
    let model: BrowserModel

    var body: some View {
        let state = model.tabs.selectedID.flatMap(model.state(of:))
        let loading = state?.isLoading == true
        // Never at 0: a sliver shows at once, so a click always looks answered.
        let progress = max(0.08, state?.progress ?? 0)
        GeometryReader { proxy in
            if loading {
                // A new load starts a new line, so it never shrinks back from the last one.
                Capsule()
                    .fill(Color.accentColor)
                    .frame(width: proxy.size.width * progress)
                    .motion(Motion.standard, value: progress)
                    .transition(.opacity)
            }
        }
        .frame(height: Self.height)
        // The page card's corners are round: keep the line inside them.
        .padding(.horizontal, PageArea.cornerRadius)
        .motion(.easeOut(duration: 0.3), value: loading)
        .accessibilityHidden(true)
    }
}
