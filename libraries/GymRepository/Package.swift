// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymRepository",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymRepository", targets: ["GymRepository"])],
    dependencies: [
        .package(path: "../GymStorage"),
        .package(path: "../GymServices"),
    ],
    targets: [
        .target(name: "GymRepository", dependencies: ["GymStorage", "GymServices"]),
        .testTarget(name: "GymRepositoryTests", dependencies: ["GymRepository"]),
    ]
)
