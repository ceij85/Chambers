// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CharlesProMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "CharlesProMacCore", targets: ["CharlesProMacCore"]),
        .executable(name: "CharlesProMac", targets: ["CharlesProMac"])
    ],
    targets: [
        .target(
            name: "CharlesProMacCore",
            path: "Sources/CharlesProMacCore"
        ),
        .executableTarget(
            name: "CharlesProMac",
            dependencies: ["CharlesProMacCore"],
            path: "Sources/CharlesProMac"
        ),
        .testTarget(
            name: "CharlesProMacTests",
            dependencies: ["CharlesProMacCore"],
            path: "Tests/CharlesProMacTests"
        )
    ]
)
