// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DisplayBar",
    platforms: [.macOS(.v14)],
    targets: [
        // Displays, their modes and DDC. No UI.
        .target(name: "DisplayKit"),
        // The menu bar app.
        .executableTarget(name: "DisplayBar", dependencies: ["DisplayKit"]),
        // The command-line tool.
        .executableTarget(name: "displayctl", dependencies: ["DisplayKit"]),
        .testTarget(name: "DisplayKitTests", dependencies: ["DisplayKit"]),
    ],
    swiftLanguageModes: [.v5]
)
