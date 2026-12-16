// swift-tools-version: 6.0
import PackageDescription

// macOS-only layers: WebKit adapter and AppKit/SwiftUI interface.
let package = Package(
    name: "BrowserKit",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "WebEngine", targets: ["WebEngine"]),
        .library(name: "BrowserUI", targets: ["BrowserUI"]),
    ],
    dependencies: [
        .package(path: "../BrowserCore"),
    ],
    targets: [
        .target(name: "WebEngine", dependencies: ["BrowserCore"]),
        .target(name: "BrowserUI", dependencies: ["BrowserCore", "WebEngine"]),
    ]
)
