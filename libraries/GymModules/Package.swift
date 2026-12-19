// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymModules",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymModules", targets: ["GymModules"])],
    dependencies: [
        .package(path: "../GymModels"),
        .package(path: "../GymRepository"),
        .package(path: "../GymServices"),
        .package(path: "../GymFeatureFlags"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://github.com/manikantanandam/ManiSwiftUIComponents.git", exact: "1.3.0"),
        .package(url: "https://github.com/skiptools/skip.git", from: "1.9.13"),
        .package(url: "https://github.com/skiptools/skip-fuse-ui.git", from: "1.0.0"),
    ],
    targets: [
        .target(name: "GymModules", dependencies: [
            .product(name: "GymModels", package: "GymModels"),
            .product(name: "GymRepository", package: "GymRepository"),
            .product(name: "GymServices", package: "GymServices"),
            .product(name: "GymFeatureFlags", package: "GymFeatureFlags"),
            .product(name: "ManiLogger", package: "ManiLogger"),
            .product(name: "ManiSwiftUIComponents", package: "ManiSwiftUIComponents"),
            // Unconditional: skipstone resolves the Kotlin side's dependencies on the host.
            .product(name: "SkipFuseUI", package: "skip-fuse-ui"),
        ],
        // Generates the SkipUIBridging conformance custom views need to render on Android.
        plugins: [.plugin(name: "skipstone", package: "skip")]),
        .testTarget(name: "GymModulesTests", dependencies: ["GymModules"]),
    ],
    swiftLanguageModes: [.v6]
)
