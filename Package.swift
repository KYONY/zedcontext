// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AgentResourceCounter",
    platforms: [.macOS(.v13)],
    targets: [
        // All logic lives in a library so it can be imported by both the app and
        // the test runner (executable targets cannot be imported).
        .target(name: "ARCCore", path: "Sources/ARCCore",
                linkerSettings: [.linkedLibrary("sqlite3")]),

        // Thin executable: just boots the AppKit app from ARCCore.
        .executableTarget(
            name: "AgentResourceCounter",
            dependencies: ["ARCCore"],
            path: "Sources/AgentResourceCounter"
        ),

        // XCTest/swift-testing require full Xcode; this CLT-compatible runner does not.
        // Run with: swift run ARCTests
        .executableTarget(
            name: "ARCTests",
            dependencies: ["ARCCore"],
            path: "Tests/ARCTests"
        ),
    ]
)
