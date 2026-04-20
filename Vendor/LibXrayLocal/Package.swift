// swift-tools-version: 6.0
import PackageDescription

/// Локальный бинарный LibXray после `./Scripts/build-libxray-ios.sh` (см. комментарий в скрипте).
let package = Package(
    name: "LibXrayLocal",
    platforms: [
        .iOS(.v18),
        .macCatalyst(.v18),
    ],
    products: [
        .library(name: "LibXray", targets: ["LibXray"]),
    ],
    targets: [
        .binaryTarget(
            name: "LibXray",
            path: "LibXray.xcframework"
        ),
    ]
)
