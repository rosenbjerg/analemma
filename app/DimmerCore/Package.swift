// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DimmerCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DimmerCore", targets: ["DimmerCore"]),
    ],
    targets: [
        .target(name: "DimmerCore"),
        .testTarget(name: "DimmerCoreTests", dependencies: ["DimmerCore"]),
    ]
)
