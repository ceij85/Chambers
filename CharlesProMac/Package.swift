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
    dependencies: [
        .package(path: "../CharlesProApple")
    ],
    targets: [
        .target(
            name: "CharlesProMacCore",
            path: "Sources/CharlesProMacCore"
        ),
        .executableTarget(
            name: "CharlesProMac",
            dependencies: ["CharlesProMacCore", .product(name: "CharlesProShared", package: "CharlesProApple")],
            path: "Sources/CharlesProMac"
        ),
        .testTarget(
            name: "CharlesProMacTests",
            dependencies: ["CharlesProMacCore"],
            path: "Tests/CharlesProMacTests"
        )
    ]
)
