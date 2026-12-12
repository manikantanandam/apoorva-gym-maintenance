// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymServices",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymServices", targets: ["GymServices"])],
    dependencies: [
        .package(path: "../GymModels"),
    ],
    targets: [
        .target(name: "GymServices", dependencies: ["GymModels"]),
        .testTarget(name: "GymServicesTests", dependencies: ["GymServices"]),
    ]
)
