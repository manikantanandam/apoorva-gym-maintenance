// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymAppCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymAppCore", targets: ["GymAppCore"])],
    dependencies: [
        .package(path: "../GymModules"),
    ],
    targets: [
        .target(name: "GymAppCore", dependencies: ["GymModules"]),
        .testTarget(name: "GymAppCoreTests", dependencies: ["GymAppCore"]),
    ]
)
