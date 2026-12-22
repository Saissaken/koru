// swift-tools-version: 6.0
import PackageDescription

// macOS-only layers: WebKit adapter, feature modules and the AppKit/SwiftUI interface.
let package = Package(
    name: "BrowserKit",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "WebEngine", targets: ["WebEngine"]),
        .library(name: "FeatureKit", targets: ["FeatureKit"]),
        .library(name: "BrowserUI", targets: ["BrowserUI"]),
        .library(name: "DarkPages", targets: ["DarkPages"]),
        .library(name: "AdBlock", targets: ["AdBlock"]),
        .library(name: "Extensions", targets: ["Extensions"]),
        .library(name: "Reader", targets: ["Reader"]),
        .library(name: "CookieBanners", targets: ["CookieBanners"]),
        .library(name: "PageAssistant", targets: ["PageAssistant"]),
        .library(name: "WebRTCProtection", targets: ["WebRTCProtection"]),
        .library(name: "HideElements", targets: ["HideElements"]),
        .library(name: "LinkHints", targets: ["LinkHints"]),
        .library(name: "FullScreenInPage", targets: ["FullScreenInPage"]),
        .library(name: "Viewer", targets: ["Viewer"]),
        // BrowserCore for the koru command line target in the Xcode project.
        .library(name: "CommandLineSupport", targets: ["CommandLineSupport"]),
        // The site icon decoder's protocol, for the IconDecoder XPC service target in the Xcode project.
        .library(name: "IconDecoding", targets: ["IconDecoding"]),
    ],
    dependencies: [
        .package(path: "../BrowserCore"),
        // Auto-updates. The standard for Mac apps outside the App Store.
        // 2.8.0 at least: earlier 2.x have CVE-2025-10015 and CVE-2025-10016 in the installer.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.0"),
    ],
    targets: [
        .target(name: "WebEngine", dependencies: ["BrowserCore", "IconDecoding"]),
        .target(name: "IconDecoding", dependencies: ["BrowserCore"]),
        // OnDeviceModel imports Foundation Models (macOS 26): weakly linked so Koru still runs on macOS 15.
        .target(name: "FeatureKit", dependencies: ["BrowserCore"], linkerSettings: [.unsafeFlags(["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"])]),
        .target(name: "CommandLineSupport", dependencies: ["BrowserCore"]),
        // Watched pages ask Foundation Models (macOS 26): weakly linked so Koru still runs on macOS 15.
        .target(name: "BrowserUI", dependencies: ["BrowserCore", "WebEngine", "FeatureKit", .product(name: "Sparkle", package: "Sparkle")],
                linkerSettings: [.unsafeFlags(["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"])]),

        // Features: each one only knows FeatureKit.
        .target(name: "DarkPages", dependencies: ["FeatureKit", "BrowserCore"],
                resources: [.copy("Resources/darkreader.js"), .copy("Resources/darkpages.js"), .copy("Resources/LICENSE-darkreader.txt")]),
        .target(name: "AdBlock", dependencies: ["FeatureKit", "BrowserCore", .product(name: "AdBlockRules", package: "BrowserCore")]),
        .target(name: "Extensions", dependencies: ["FeatureKit", "BrowserCore"]),
        .target(name: "Reader", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/Readability.js"), .copy("Resources/LICENSE-readability.md")]),
        .target(name: "CookieBanners", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/autoconsent.js"), .copy("Resources/autoconsent-rules.json"), .copy("Resources/LICENSE-autoconsent.txt")]),
        // Apple's on-device model, through FeatureKit's weak link to Foundation Models.
        .target(name: "PageAssistant", dependencies: ["FeatureKit", "BrowserCore"]),
        .target(name: "WebRTCProtection", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/webrtc-protection.js")]),
        .target(name: "HideElements", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/hide-elements.js")]),
        .target(name: "LinkHints", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/link-hints.js")]),
        .target(name: "FullScreenInPage", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/full-screen-in-page.js")]),
        .target(name: "Viewer", dependencies: ["FeatureKit", "BrowserCore"], resources: [.copy("Resources/viewer.js")]),
    ]
)
