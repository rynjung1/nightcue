// swift-tools-version: 6.0

import PackageDescription

// iOS frameworks: test on a simulator with `xcodebuild test`, not `swift test`.
// Feature modules depend on NightcueCore only, never on each other. They meet in the app.
// NightcueUI also gets the fakes, for `#if DEBUG` previews; scripts/check-imports.sh enforces that.
let modules = ["NightcueSessions", "NightcueAudio", "NightcueSensing", "NightcueUI"]

let core = Target.Dependency.product(name: "NightcueCore", package: "Shared")
let testSupport = Target.Dependency.product(name: "NightcueTestSupport", package: "Shared")

let package = Package(
    name: "Features",
    platforms: [.iOS("26.5")],
    products: modules.map { .library(name: $0, targets: [$0]) },
    dependencies: [.package(path: "../Shared")],
    targets: modules.flatMap { module -> [Target] in
        let dependencies = module == "NightcueUI" ? [core, testSupport] : [core]
        let testDependencies: [Target.Dependency] = [.target(name: module), core, testSupport]
        return [
            .target(name: module, dependencies: dependencies),
            .testTarget(name: module + "Tests", dependencies: testDependencies),
            .testTarget(name: module + "AcceptanceTests", dependencies: testDependencies),
        ]
    }
)
