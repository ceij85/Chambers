// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CharlesProApple",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
        .watchOS(.v10)
    ],
    products: [
        .library(name: "CharlesProShared", targets: ["CharlesProShared"])
    ],
    targets: [
        .target(
            name: "CharlesProShared",
            path: "Sources/CharlesProShared",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "CharlesProSharedTests",
            dependencies: ["CharlesProShared"],
            path: "Tests/CharlesProSharedTests"
        )
    ]
)
