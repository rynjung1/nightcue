// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "ButtonsKit",
    platforms: [.iOS("26.5")],
    // Linked by the app and by its widget extension, as NightcueSessions is.
    products: [.library(name: "ButtonsKit", targets: ["ButtonsKit"])],
    targets: [
        .target(name: "ButtonsKit"),
        .testTarget(name: "ButtonsKitTests", dependencies: ["ButtonsKit"]),
    ]
)
