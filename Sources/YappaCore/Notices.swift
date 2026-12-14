/// Credit for something by others that Yappa ships or downloads.
public struct Notice: Sendable {
    public let name: String
    public let author: String
    public let license: String
    public let link: String
}

/// What `yappa notices` shows. NOTICES.md has the same list with the license texts, so change both together.
public enum Notices {
    public static let fullText = "\(About.repository)/blob/main/NOTICES.md"

    public static let all: [Notice] = [
        Notice(
            name: "S1-mini",
            author: "Superwhisper; 8-bit MLX build by mlx-community",
            license: "Apache 2.0 with a naming clause",
            link: "https://huggingface.co/superwhisper/s1-mini"),
        Notice(
            name: "Qwen3-0.6B",
            author: "Alibaba Cloud",
            license: "Apache 2.0",
            link: "https://huggingface.co/Qwen/Qwen3-0.6B"),
        Notice(
            name: "Parakeet Ultra",
            author: "moondream and NVIDIA; Core ML conversion by FluidInference",
            license: "CC BY 4.0",
            link: "https://huggingface.co/moondream/parakeet-ultra"),
        Notice(
            name: "Silero VAD",
            author: "Silero Team; Core ML conversion by FluidInference",
            license: "MIT",
            link: "https://github.com/snakers4/silero-vad"),
        Notice(
            name: "FluidAudio",
            author: "FluidInference",
            license: "Apache 2.0",
            link: "https://github.com/FluidInference/FluidAudio"),
        Notice(
            name: "fastcluster",
            author: "Daniel Müllner and Google",
            license: "BSD 2-Clause",
            link: "https://danifold.net"),
        Notice(
            name: "text-processing-rs",
            author: "FluidInference and NVIDIA (modified rules from NeMo-text-processing)",
            license: "Apache 2.0",
            link: "https://github.com/FluidInference/text-processing-rs"),
        Notice(
            name: "swift-argument-parser",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-argument-parser"),
        Notice(
            name: "Noora",
            author: "Tuist",
            license: "MIT",
            link: "https://github.com/tuist/Noora"),
        Notice(
            name: "Rainbow",
            author: "Wei Wang",
            license: "MIT",
            link: "https://github.com/onevcat/Rainbow"),
        Notice(
            name: "swift-log",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-log"),
        Notice(
            name: "path",
            author: "Tuist",
            license: "MIT",
            link: "https://github.com/tuist/path"),
        Notice(
            name: "Yams",
            author: "JP Simard; its LibYAML by Kirill Simonov and Ingy döt Net",
            license: "MIT",
            link: "https://github.com/jpsim/Yams"),
        Notice(
            name: "MLX",
            author: "Apple and ml-explore",
            license: "MIT",
            link: "https://github.com/ml-explore/mlx"),
        Notice(
            name: "Code inside MLX: PocketFFT, metal-cpp, nlohmann json, fmt, mlx-c, gguf-tools",
            author: "Max-Planck-Society, Apple, Niels Lohmann, Victor Zverovich, ml-explore, Georgi Gerganov",
            license: "BSD 3-Clause, Apache 2.0, MIT",
            link: "https://github.com/ml-explore/mlx/blob/main/ACKNOWLEDGMENTS.md"),
        Notice(
            name: "mlx-swift",
            author: "Apple and ml-explore",
            license: "MIT",
            link: "https://github.com/ml-explore/mlx-swift"),
        Notice(
            name: "mlx-swift-lm",
            author: "Apple and ml-explore",
            license: "MIT",
            link: "https://github.com/ml-explore/mlx-swift-lm"),
        Notice(
            name: "swift-transformers",
            author: "Hugging Face",
            license: "Apache 2.0",
            link: "https://github.com/huggingface/swift-transformers"),
        Notice(
            name: "swift-huggingface",
            author: "Hugging Face",
            license: "Apache 2.0",
            link: "https://github.com/huggingface/swift-huggingface"),
        Notice(
            name: "swift-jinja",
            author: "Hugging Face",
            license: "Apache 2.0",
            link: "https://github.com/huggingface/swift-jinja"),
        Notice(
            name: "EventSource",
            author: "Mattt",
            license: "MIT",
            link: "https://github.com/mattt/EventSource"),
        Notice(
            name: "yyjson",
            author: "YaoYuan",
            license: "MIT",
            link: "https://github.com/ibireme/yyjson"),
        Notice(
            name: "swift-crypto",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-crypto"),
        Notice(
            name: "swift-asn1",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-asn1"),
        Notice(
            name: "swift-collections",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-collections"),
        Notice(
            name: "swift-numerics",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/apple/swift-numerics"),
        Notice(
            name: "swift-syntax",
            author: "Apple",
            license: "Apache 2.0",
            link: "https://github.com/swiftlang/swift-syntax"),
    ]

    public static var text: String {
        let entries = all.map { "\($0.name)\n  \($0.author)\n  \($0.license)\n  \($0.link)" }
        return (entries + ["Full notices and license texts: \(fullText)"]).joined(separator: "\n\n")
    }
}
