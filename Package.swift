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
            checksum: "e15684b5657470dcbe833093f5ac3e0f052a2b8af62da2f073d52f94693a540b"
        )
    ]
)
