// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FluentMate",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "FluentMateCore", targets: ["FluentMateCore"]),
        .executable(name: "FluentMateApp", targets: ["FluentMateApp"])
    ],
    targets: [
        .target(
            name: "FluentMateCore",
            path: "Sources/FluentMateCore"
        ),
        .executableTarget(
            name: "FluentMateApp",
            dependencies: ["FluentMateCore"],
            path: "Sources/FluentMateApp"
        ),
        .testTarget(
            name: "FluentMateCoreTests",
            dependencies: ["FluentMateCore"],
            path: "Tests/FluentMateCoreTests"
        )
    ]
)
