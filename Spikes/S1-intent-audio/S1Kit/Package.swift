// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "S1Kit",
    platforms: [.iOS("26.5")],
    products: [
        .library(name: "S1Kit", targets: ["S1Kit"]),
        // Apart from the rest, so that one version of the app can do without it.
        .library(name: "S1PackageIntent", targets: ["S1PackageIntent"]),
    ],
    targets: [
        .target(name: "S1Kit"),
        .target(name: "S1PackageIntent", dependencies: ["S1Kit"]),
        .testTarget(name: "S1KitTests", dependencies: ["S1Kit", "S1PackageIntent"]),
    ]
)
