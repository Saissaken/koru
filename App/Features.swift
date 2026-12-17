import AdBlock
import CookieBanners
import DarkPages
import Extensions
import FeatureKit
import HideElements
import LinkHints
import Reader
import PageAssistant
import WebRTCProtection

/// Every optional feature in the app. Remove a line (and its target) to drop a feature.
@MainActor
let features: [any BrowserFeature] = [
    DarkPagesFeature(),
    AdBlockFeature(),
    ExtensionsFeature(),
    ReaderFeature(),
    CookieBannersFeature(),
    PageAssistantFeature(),
    WebRTCProtectionFeature(),
    HideElementsFeature(),
    LinkHintsFeature(),
]
