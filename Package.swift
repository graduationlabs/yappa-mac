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
        .package(url: "https://github.com/tuist/Noora", .upToNextMinor(from: "0.57.9")),
        // Runs S1-mini. Its default traits bring in model downloaders and a tokenizer that are not used.
        .package(
            url: "https://github.com/ml-explore/mlx-swift-lm", .upToNextMinor(from: "3.33.0"), traits: []),
        .package(url: "https://github.com/ml-explore/mlx-swift", .upToNextMinor(from: "0.33.1")),
        .package(url: "https://github.com/huggingface/swift-transformers", .upToNextMinor(from: "1.4.0")),
    ],
    targets: [
        // The number converter, built by numbers/build.sh and kept on a release of this repository.
        .binaryTarget(
            name: "YappaNumbers",
            url: "https://github.com/graduationlabs/yappa-mac/releases/download/numbers-library-0.3.5-1/"
                + "YappaNumbers.xcframework.zip",
            checksum: "78cae0f506eea85107333de4b94c8876c1cc291e3326aca8047fc5c2b2f12458"),
        .target(name: "YappaCore", dependencies: ["Yams", "YappaNumbers"]),
        .executableTarget(
            name: "yappa",
            dependencies: [
                "YappaCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "Noora", package: "Noora"),
                .product(name: "MLX", package: "mlx-swift"),
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "Hub", package: "swift-transformers"),
                .product(name: "Tokenizers", package: "swift-transformers"),
            ],
            exclude: ["Info.plist", "Yappa.entitlements"],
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
