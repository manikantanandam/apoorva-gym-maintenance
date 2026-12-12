// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymModels",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymModels", targets: ["GymModels"])],
    dependencies: [
    ],
    targets: [
        .target(name: "GymModels", dependencies: []),
        .testTarget(name: "GymModelsTests", dependencies: ["GymModels"]),
    ]
)
