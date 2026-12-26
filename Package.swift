// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BetterMessage",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: URL policy and the rules that decide what becomes a notification.
        .target(name: "BetterMessageCore"),

        .testTarget(name: "BetterMessageCoreTests", dependencies: ["BetterMessageCore"]),
    ]
)
