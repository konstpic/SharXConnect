// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SharXCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [
        .library(name: "SharXCore", targets: ["SharXCore"]),
    ],
    targets: [
        .target(
            name: "SharXCore",
            resources: [
                .process("Resources"),
            ],
            swiftSettings: [
                .enableUpcomingFeature("StrictConcurrency"),
            ]
        ),
        .testTarget(
            name: "SharXCoreTests",
            dependencies: ["SharXCore"]
        ),
    ]
)
