// swift-tools-version: 6.0

import PackageDescription

// Runs recorded nights through the cue controller:
//   swift run --package-path Tools/replay replay <file>...
let package = Package(
    name: "replay",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "replay", targets: ["replay"])],
    dependencies: [.package(path: "../../Packages/Shared")],
    targets: [
        .target(
            name: "ReplayReport",
            dependencies: [
                .product(name: "NightcueCore", package: "Shared"),
                .product(name: "NightcuePolicy", package: "Shared"),
            ]
        ),
        .executableTarget(name: "replay", dependencies: ["ReplayReport"]),
        .testTarget(
            name: "ReplayReportTests",
            dependencies: [
                "ReplayReport",
                .product(name: "NightcueCore", package: "Shared"),
                .product(name: "NightcuePolicy", package: "Shared"),
            ]
        ),
    ]
)
