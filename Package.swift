// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "yapper",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "yapper", targets: ["yapper"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.0"),
        .package(url: "https://github.com/jpsim/Yams", from: "6.0.0"),
    ],
    targets: [
        .target(name: "YapperCore", dependencies: ["Yams"]),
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
