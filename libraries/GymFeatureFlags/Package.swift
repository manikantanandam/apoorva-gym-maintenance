// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymFeatureFlags",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymFeatureFlags", targets: ["GymFeatureFlags"])],
    dependencies: [
        .package(path: "../GymModels"),
    ],
    targets: [
        .target(name: "GymFeatureFlags", dependencies: ["GymModels"]),
        .testTarget(name: "GymFeatureFlagsTests", dependencies: ["GymFeatureFlags"]),
    ]
)
