// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "yappa",
    platforms: [.macOS(.v26)],
    products: [.executable(name: "yappa", targets: ["yappa"])],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.8.0"),
        .package(url: "https://github.com/jpsim/Yams", from: "6.0.0"),
        .package(url: "https://github.com/FluidInference/FluidAudio.git", from: "0.18.6", traits: []),
    ],
    targets: [
        .target(name: "YappaCore", dependencies: ["Yams"]),
        .executableTarget(
            name: "yappa",
            dependencies: [
                "YappaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FluidAudio", package: "FluidAudio"),
            ],
            exclude: ["Info.plist"],
            // A bare program has no Info.plist of its own, and macOS kills one that opens the microphone
            // without saying why.
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                    "-Xlinker", "Sources/yappa/Info.plist",
                ])
            ]
        ),
        .testTarget(name: "yappaTests", dependencies: ["yappa", "YappaCore"], path: "Tests/yappaTests"),
    ]
)
