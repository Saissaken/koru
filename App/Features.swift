import AdBlock
import CookieBanners
import DarkPages
import Extensions
import FeatureKit
import FullScreenInPage
import HideElements
import LinkHints
import Reader
import PageAssistant
import Viewer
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
    FullScreenInPageFeature(),
    ViewerFeature(),
]
