import AdBlock
import CookieBanners
import DarkPages
import FeatureKit
import Reader
import PageAssistant

/// Every optional feature in the app. Remove a line (and its target) to drop a feature.
@MainActor
let features: [any BrowserFeature] = [
    DarkPagesFeature(),
    AdBlockFeature(),
    ReaderFeature(),
    CookieBannersFeature(),
    PageAssistantFeature(),
]
