// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymRepository",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymRepository", targets: ["GymRepository"])],
    dependencies: [
        .package(path: "../GymModels"),
        .package(path: "../GymStorage"),
        .package(path: "../GymServices"),
    ],
    targets: [
        .target(name: "GymRepository", dependencies: [.product(name: "GymModels", package: "GymModels"), "GymStorage", "GymServices"]),
        .testTarget(name: "GymRepositoryTests", dependencies: ["GymRepository", "GymServices", .product(name: "GymModels", package: "GymModels"), .product(name: "GymStorage", package: "GymStorage")]),
    ]
)
