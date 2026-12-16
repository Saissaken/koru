// swift-tools-version: 6.0
import PackageDescription

// Pure Swift: no AppKit, no WebKit. Builds and tests on Linux too.
let package = Package(
    name: "BrowserCore",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "BrowserCore", targets: ["BrowserCore"]),
    ],
    targets: [
        .target(name: "BrowserCore"),
        .testTarget(name: "BrowserCoreTests", dependencies: ["BrowserCore"]),
    ]
)
