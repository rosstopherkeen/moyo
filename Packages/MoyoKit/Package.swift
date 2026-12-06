// swift-tools-version: 6.2
import PackageDescription

// Rules and data logic with no SwiftUI, AppKit or Metal, so `swift test`
// runs them without the app. The app (and later the screensaver) link it.
let package = Package(
    name: "MoyoKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "MoyoKit", targets: ["MoyoKit"]),
    ],
    targets: [
        .target(name: "MoyoKit"),
        .testTarget(name: "MoyoKitTests", dependencies: ["MoyoKit"]),
    ]
)
