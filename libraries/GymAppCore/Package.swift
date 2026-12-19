// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymAppCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymAppCore", targets: ["GymAppCore"])],
    dependencies: [
        .package(path: "../GymModels"),
        .package(path: "../GymRepository"),
        .package(path: "../GymServices"),
        .package(path: "../GymStorage"),
        .package(path: "../GymModules"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://github.com/manikantanandam/ManiSwiftUIComponents.git", exact: "1.3.0"),
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.13"),
        .package(url: "https://github.com/skiptools/skip-fuse-ui.git", from: "1.0.0"),
    ],
    targets: [
        .target(name: "GymAppCore", dependencies: [
            .product(name: "GymModels", package: "GymModels"),
            .product(name: "GymRepository", package: "GymRepository"),
            .product(name: "GymServices", package: "GymServices"),
            .product(name: "GymStorage", package: "GymStorage"),
            .product(name: "GymModules", package: "GymModules"),
            .product(name: "ManiLogger", package: "ManiLogger"),
            .product(name: "ManiSwiftUIComponents", package: "ManiSwiftUIComponents"),
            .product(name: "SkipFuseUI", package: "skip-fuse-ui"),
        ], plugins: [.plugin(name: "skipstone", package: "skip")]),
        .testTarget(name: "GymAppCoreTests", dependencies: ["GymAppCore"]),
    ]
)
