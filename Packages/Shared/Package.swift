// swift-tools-version: 6.0

import PackageDescription

// Pure Swift: every target builds with `swift test` on macOS and Linux.
// scripts/check-imports.sh enforces the import rules; undeclared imports are not
// always caught by the build.
let package = Package(
    name: "Shared",
    platforms: [.iOS("26.5"), .macOS(.v15)],
    products: [
        .library(name: "NightcueCore", targets: ["NightcueCore"]),
        .library(name: "NightcueTestSupport", targets: ["NightcueTestSupport"]),
        .library(name: "NightcuePolicy", targets: ["NightcuePolicy"]),
        .library(name: "NightcueNight", targets: ["NightcueNight"]),
    ],
    targets: [
        .target(name: "NightcueCore"),
        .target(name: "NightcueTestSupport", dependencies: ["NightcueCore"]),
        .target(name: "NightcuePolicy", dependencies: ["NightcueCore"]),
        .target(name: "NightcueNight", dependencies: ["NightcueCore"]),
        .testTarget(
            name: "NightcueCoreTests",
            dependencies: ["NightcueCore", "NightcueTestSupport"]
        ),
        .testTarget(
            name: "NightcueCoreAcceptanceTests",
            dependencies: ["NightcueCore", "NightcueTestSupport"]
        ),
        .testTarget(
            name: "NightcuePolicyTests",
            dependencies: ["NightcueCore", "NightcuePolicy", "NightcueTestSupport"]
        ),
        .testTarget(
            name: "NightcuePolicyAcceptanceTests",
            dependencies: ["NightcueCore", "NightcuePolicy", "NightcueTestSupport"]
        ),
        .testTarget(
            name: "NightcueNightTests",
            dependencies: ["NightcueCore", "NightcueNight", "NightcueTestSupport"]
        ),
        .testTarget(
            name: "NightcueNightAcceptanceTests",
            dependencies: [
                "NightcueCore", "NightcueNight", "NightcuePolicy", "NightcueTestSupport",
            ]
        ),
    ]
)
