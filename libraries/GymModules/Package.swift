// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymModules",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymModules", targets: ["GymModules"])],
    dependencies: [
        .package(path: "../GymRepository"),
        .package(path: "../GymFeatureFlags"),
    ],
    targets: [
        .target(name: "GymModules", dependencies: ["GymRepository", "GymFeatureFlags"]),
        .testTarget(name: "GymModulesTests", dependencies: ["GymModules"]),
    ]
)
