// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "yapper",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "yapper", targets: ["yapper"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.0")
    ],
    targets: [
        .target(name: "YapperCore"),
        .executableTarget(
            name: "yapper",
            dependencies: [
                "YapperCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(name: "yapperTests", dependencies: ["yapper", "YapperCore"], path: "Tests/yapperTests"),
    ]
)
