// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "THLPlayer",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .tvOS(.v15)
    ],
    products: [
        .library(
            name: "THLPlayer",
            targets: ["THLPlayer"]
        )
    ],
    targets: [
        .binaryTarget(
            name: "THLPlayer",
            url: "https://github.com/never88gone/THLPlayer/releases/download/0.0.1/THLPlayer.xcframework.zip",
            checksum: "d4f686b67ede1d1d0f89d7c4e775e131776e993bce63ffd1ef28b5db5352ac1f"
        )
    ]
)
