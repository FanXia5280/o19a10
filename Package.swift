// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "HeZhangCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "HeZhangCore", targets: ["HeZhangCore"])],
    targets: [
        .target(name: "HeZhangCore", path: "HeZhang/Core"),
        .testTarget(name: "HeZhangCoreTests", dependencies: ["HeZhangCore"], path: "Tests/HeZhangCoreTests"),
        .target(name: "HeZhangUpdateCore", path: "HeZhang/Updates",
                exclude: ["UpdateManager.swift", "UpdateViews.swift"], sources: ["UpdateTypes.swift"]),
        .testTarget(name: "HeZhangUpdateTests", dependencies: ["HeZhangUpdateCore"], path: "Tests/HeZhangUpdateTests")
    ],
    swiftLanguageVersions: [.v5]
)
