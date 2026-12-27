// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BetterMessage",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: URL policy and the rules that decide what becomes a notification.
        .target(name: "BetterMessageCore"),

        // Everything that knows how Facebook's page is built: selectors, text markers,
        // injected JavaScript and the bridge. When Facebook changes, only this target should.
        // The scripts are compiled into the binary, so the code signature covers them.
        .target(
            name: "FacebookPage",
            dependencies: ["BetterMessageCore"],
            resources: [
                .embedInCode("Scripts/page-config.js"),
                .embedInCode("Scripts/notification-shim.js"),
                .embedInCode("Scripts/keep-worker-alive.js"),
                .embedInCode("Scripts/chat-list-observer.js"),
                .embedInCode("Scripts/messages-only.js"),
                .embedInCode("Scripts/hide-typing.js"),
                .embedInCode("Scripts/message-box.js"),
                .embedInCode("Scripts/message-box-owner.js"),
            ]
        ),

        // The AppKit app. build.sh wraps this binary in Better Message.app.
        .executableTarget(name: "BetterMessage", dependencies: ["BetterMessageCore", "FacebookPage"]),

        .testTarget(name: "BetterMessageCoreTests", dependencies: ["BetterMessageCore"]),
        // Runs the real scripts in a real WKWebView against invented pages. No network, no account.
        .testTarget(
            name: "FacebookPageTests",
            dependencies: ["BetterMessage", "FacebookPage", "BetterMessageCore"],
            exclude: ["Fixtures"]
        ),
    ]
)
