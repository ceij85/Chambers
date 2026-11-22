// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CharlesProMac",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "CharlesProMac", targets: ["CharlesProMac"])
    ],
    targets: [
        .executableTarget(
            name: "CharlesProMac",
            path: "Sources/CharlesProMac"
        )
    ]
)
