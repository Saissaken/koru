import BrowserCore
import FeatureKit
import SwiftUI

/// A feature's own choice under its toggle. It runs the feature's command, so the change is a command too.
struct FeatureToggleRow: View {
    let model: BrowserModel
    let toggle: FeatureToggle
    @State private var isOn: Bool

    init(model: BrowserModel, toggle: FeatureToggle) {
        self.model = model
        self.toggle = toggle
        _isOn = State(initialValue: toggle.isOn())
    }

    var body: some View {
        Toggle(isOn: Binding(get: { isOn }, set: { value in
            isOn = value
            model.perform(CommandInvocation(toggle.command, ["enabled": .boolean(value)]))
        })) {
            Text(toggle.title)
            Text(toggle.summary)
        }
        .onAppear { isOn = toggle.isOn() }
    }
}
