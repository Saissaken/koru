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
    ],
    dependencies: [
        .package(path: "../BrowserCore"),
        // Auto-updates. The standard for Mac apps outside the App Store.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .target(name: "WebEngine", dependencies: ["BrowserCore"]),
        .target(name: "FeatureKit"),
        .target(name: "BrowserUI", dependencies: ["BrowserCore", "WebEngine", "FeatureKit", .product(name: "Sparkle", package: "Sparkle")]),

        // Features: each one only knows FeatureKit.
        .target(name: "DarkPages", dependencies: ["FeatureKit"], resources: [.copy("Resources/darkreader.js"), .copy("Resources/LICENSE-darkreader.txt")]),
    ]
)
