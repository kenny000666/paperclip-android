// swift-tools-version: 6.0
// The Paperclip native iOS client. Builds with SwiftPM; run
// `swift package generate-xcodeproj` to produce an Xcode project + scheme.
// Upstream API contract is grounded in the Android ApiClient.kt / Models.kt
// and the bundled demo server (tools/demo-server/demo_server.py).
import PackageDescription

let package = Package(
    name: "Paperclip",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "Paperclip",
            targets: ["PaperclipApp"]
        ),
    ],
    dependencies: [],
    targets: [
        .target(
            name: "PaperclipApp",
            dependencies: [],
            path: "Sources/PaperclipApp"
        ),
        .testTarget(
            name: "PaperclipTests",
            dependencies: ["PaperclipApp"],
            path: "Tests/PaperclipTests"
        ),
    ]
)
