// swift-tools-version: 6.0
import PackageDescription

// Pure Swift: no AppKit, no WebKit. Builds and tests on Linux too.
let package = Package(
    name: "BrowserCore",
    platforms: [.macOS("15.4")],
    products: [
        .library(name: "BrowserCore", targets: ["BrowserCore"]),
        // The ad blocker's rules: filter lists to WebKit content rules. Only the AdBlock feature uses it.
        .library(name: "AdBlockRules", targets: ["AdBlockRules"]),
        // The command line and MCP bridge shipped inside the app.
        .executable(name: "koru", targets: ["koru"]),
        // Times the core's hot paths; CI compares the result with benchmarks/core-linux.json.
        .executable(name: "koru-bench", targets: ["koru-bench"]),
    ],
    targets: [
        .target(name: "BrowserCore"),
        // A feature's Foundation-only logic lives beside the core, not in it, and is still tested on Linux.
        .target(name: "AdBlockRules", dependencies: ["BrowserCore"]),
        .executableTarget(name: "koru", dependencies: ["BrowserCore"]),
        .executableTarget(name: "koru-bench", dependencies: ["BrowserCore", "AdBlockRules"]),
        .testTarget(name: "BrowserCoreTests", dependencies: ["BrowserCore", "AdBlockRules"]),
    ]
)
