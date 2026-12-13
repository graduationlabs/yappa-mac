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
            name: "MLX, mlx-swift and mlx-swift-lm",
            author: "Apple and ml-explore",
            license: "MIT",
            link: "https://github.com/ml-explore/mlx"),
    ]

    public static var text: String {
        let entries = all.map { "\($0.name)\n  \($0.author)\n  \($0.license)\n  \($0.link)" }
        return (entries + ["Full notices and license texts: \(fullText)"]).joined(separator: "\n\n")
    }
}
