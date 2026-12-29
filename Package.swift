// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Wrasse",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WrasseCore"),
        .executableTarget(name: "Wrasse", dependencies: ["WrasseCore"]),
        // Plain executable instead of XCTest, so it runs without the full Xcode app.
        .executableTarget(name: "WrasseChecks", dependencies: ["WrasseCore"]),
    ]
)
