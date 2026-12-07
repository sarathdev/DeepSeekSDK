// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DeepSeekSDK",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .tvOS(.v15),
        .watchOS(.v8),
        .visionOS(.v1),
    ],
    products: [
        .library(name: "DeepSeekSDK", targets: ["DeepSeekSDK"]),
    ],
    targets: [
        .target(name: "DeepSeekSDK"),
        .testTarget(name: "DeepSeekSDKTests", dependencies: ["DeepSeekSDK"]),
    ]
)
