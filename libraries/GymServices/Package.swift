// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GymServices",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GymServices", targets: ["GymServices"])],
    dependencies: [
        .package(path: "../GymModels"),
        .package(url: "https://github.com/manikantanandam/ManiLogger.git", exact: "1.2.1"),
        .package(url: "https://source.skip.tools/skip-firebase.git", "0.21.0"..<"2.0.0"),
    ],
    targets: [
        .target(name: "GymServices", dependencies: [
            .product(name: "GymModels", package: "GymModels"),
            .product(name: "ManiLogger", package: "ManiLogger"),
            .product(name: "SkipFirebaseCore", package: "skip-firebase"),
            .product(name: "SkipFirebaseAuth", package: "skip-firebase"),
            .product(name: "SkipFirebaseFirestore", package: "skip-firebase"),
            .product(name: "SkipFirebaseAnalytics", package: "skip-firebase"),
            .product(name: "SkipFirebaseCrashlytics", package: "skip-firebase"),
        ]),
        .testTarget(name: "GymServicesTests", dependencies: ["GymServices"]),
    ],
    swiftLanguageModes: [.v6]
)
