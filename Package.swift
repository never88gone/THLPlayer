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
            checksum: "a77d061dc6e91bdfd6bf369d56be7b197e763ccc75f55314d23507108adb837f"
        )
    ]
)
