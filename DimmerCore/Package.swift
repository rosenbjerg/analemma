// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DimmerCore",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "DimmerCore", targets: ["DimmerCore"]),
        .library(name: "DisplayIO", targets: ["DisplayIO"]),
        .executable(name: "dimmer-probe", targets: ["dimmer-probe"]),
    ],
    targets: [
        .target(name: "DimmerCore"),
        .target(
            name: "DisplayIO",
            dependencies: ["DimmerCore"],
            linkerSettings: [.linkedFramework("IOKit"), .linkedFramework("CoreGraphics"), .linkedFramework("ColorSync")]),
        .executableTarget(name: "dimmer-probe", dependencies: ["DimmerCore", "DisplayIO"]),
        .testTarget(name: "DimmerCoreTests", dependencies: ["DimmerCore"]),
    ]
)
