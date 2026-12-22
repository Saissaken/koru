import BrowserCore
import FeatureKit
import SwiftUI

/// Natural-language commands in ⌘T, off and explained where Apple's model isn't available.
struct NaturalLanguageSection: View {
    @Bindable var model: BrowserModel

    var body: some View {
        let reason = OnDeviceModel.unavailableReason
        Section {
            Toggle(isOn: Binding(
                get: { model.settings.naturalLanguageCommands },
                set: { model.perform(CommandInvocation(.settingsNaturalLanguage, ["enabled": .boolean($0)])) }
            )) {
                Label {
                    Text("Natural-language commands")
                } icon: {
                    SparkleIcon(isAnimating: false)
                }
            }
            .disabled(reason != nil)
        } footer: {
            Footer(reason.map { LocalizedStringKey($0) }
                   ?? "Type what you want in ⌘T, like “close all YouTube tabs”. Apple Intelligence works it out on this Mac; nothing is sent anywhere.")
        }
    }
}
