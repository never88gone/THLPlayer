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
            checksum: "c915f784dea873382d44de9d88756a89aff34faf7284597f0713d721f544ebf0"
        )
    ]
)
