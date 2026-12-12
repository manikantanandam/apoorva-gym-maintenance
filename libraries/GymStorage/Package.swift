// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymStorage",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymStorage", targets: ["GymStorage"])],
    dependencies: [
        .package(path: "../GymModels"),
    ],
    targets: [
        .target(name: "GymStorage", dependencies: ["GymModels"]),
        .testTarget(name: "GymStorageTests", dependencies: ["GymStorage"]),
    ]
)
