// swift-tools-version: 6.0
import PackageDescription

// Pure Swift: no AppKit, no WebKit. Builds and tests on Linux too.
let package = Package(
    name: "BrowserCore",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "BrowserCore", targets: ["BrowserCore"]),
        // The command line and MCP bridge shipped inside the app.
        .executable(name: "koru", targets: ["koru"]),
        // Times the core's hot paths; CI compares the result with benchmarks/core-linux.json.
        .executable(name: "koru-bench", targets: ["koru-bench"]),
    ],
    targets: [
        .target(name: "BrowserCore"),
        .executableTarget(name: "koru", dependencies: ["BrowserCore"]),
        .executableTarget(name: "koru-bench", dependencies: ["BrowserCore"]),
        .testTarget(name: "BrowserCoreTests", dependencies: ["BrowserCore"]),
    ]
)
