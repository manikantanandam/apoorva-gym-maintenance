// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymStorage",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymStorage", targets: ["GymStorage"])],
    dependencies: [
        .package(path: "../GymModels"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://github.com/skiptools/skip-sql.git", exact: "0.16.1"),
    ],
    targets: [
        .target(name: "GymStorage", dependencies: [
            .product(name: "GymModels", package: "GymModels"),
            .product(name: "ManiLogger", package: "ManiLogger"),
            // SkipSQLPlus bundles SQLite (Android has no platform SQLite C library); the only SQL product to link.
            .product(name: "SkipSQLPlus", package: "skip-sql"),
        ]),
        .testTarget(name: "GymStorageTests", dependencies: ["GymStorage", .product(name: "GymModels", package: "GymModels")]),
    ],
    swiftLanguageModes: [.v6]
)
