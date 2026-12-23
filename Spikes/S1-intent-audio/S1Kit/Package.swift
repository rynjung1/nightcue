// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "S1Kit",
    platforms: [.iOS("26.5")],
    products: [.library(name: "S1Kit", targets: ["S1Kit"])],
    targets: [
        .target(name: "S1Kit"),
        .testTarget(name: "S1KitTests", dependencies: ["S1Kit"]),
    ]
)
