import CryptoKit
import Foundation
import Hub
import MLX
import MLXLLM
import MLXLMCommon
import Tokenizers
import YappaCore

/// S1-mini, run with MLX. It is downloaded only when the user asks, loaded while you dictate and
/// unloaded when it has not been used for a while.
actor S1MiniCleanup: CleanupModel {
    /// Answers one message with a loaded model.
    typealias Loaded = @Sendable (String) async throws -> String

    private let isDownloaded: @Sendable () -> Bool
    private let fetchFiles: @Sendable () async throws -> Void
    private let open: @Sendable () async throws -> Loaded
    private let release: @Sendable () -> Void
    private let idle: Duration
    private var loading: Task<Loaded, any Error>?
    private var unloading: Task<Void, Never>?
    private var fetching: Task<Void, any Error>?
    private var uses = 0

    init(
        isDownloaded: @escaping @Sendable () -> Bool,
        download: @escaping @Sendable () async throws -> Void,
        open: @escaping @Sendable () async throws -> Loaded,
        release: @escaping @Sendable () -> Void = {},
        idle: Duration = .seconds(300)
    ) {
        self.isDownloaded = isDownloaded
        fetchFiles = download
        self.open = open
        self.release = release
        self.idle = idle
    }

    nonisolated var unavailable: String? {
        isDownloaded() ? nil : "S1-mini is not downloaded yet"
    }

    /// Whether the model is in memory or on its way there.
    var isLoaded: Bool { loading != nil }

    /// Loads it, if it is there.
    func prepare() async throws {
        guard isDownloaded() else { return }
        try await use { _ in }
    }

    /// Asked for twice, it is downloaded once.
    func download() async throws {
        if isDownloaded() { return }
        let task = fetching ?? Task { try await self.fetchFiles() }
        fetching = task
        defer { fetching = nil }
        try await task.value
    }

    func clean(_ text: String) async throws -> String {
        try await use { model in
            var answers: [String] = []
            for piece in S1Mini.pieces(of: text) {
                try Task.checkCancellation()
                answers.append(try await model(piece))
            }
            return S1Mini.joined(answers)
        }
    }

    /// Runs with the model loaded, and starts the wait to unload it afterwards.
    private func use<T: Sendable>(_ body: (Loaded) async throws -> T) async throws -> T {
        uses += 1
        unloading?.cancel()
        defer {
            uses -= 1
            if uses == 0 { unloadLater() }
        }
        return try await body(try await model())
    }

    /// Everything that asks while the model is on its way waits for that same load.
    private func model() async throws -> Loaded {
        let task =
            loading
            ?? Task {
                guard self.isDownloaded() else { throw ModelNotDownloaded() }
                return try await self.open()
            }
        loading = task
        do {
            return try await task.value
        } catch {
            loading = nil  // try again next time
            throw error
        }
    }

    private func unloadLater() {
        unloading = Task {
            try? await Task.sleep(for: idle)
            guard !Task.isCancelled, uses == 0, loading != nil else { return }
            loading = nil
            release()
        }
    }
}

extension S1MiniCleanup {
    private static var models: URL {
        URL.applicationSupportDirectory.appending(path: "yappa/models")
    }

    private static var folder: URL {
        models.appending(path: "models/\(S1Mini.repository)")
    }

    /// Written once the weights have been checked.
    private static var verified: URL {
        folder.appending(path: "verified-\(S1Mini.revision)")
    }

    /// The real model.
    static func installed(
        log: @escaping @Sendable (String) -> Void,
        status: @escaping @Sendable (ModelStatus) -> Void = { _ in }
    ) -> S1MiniCleanup {
        S1MiniCleanup(
            isDownloaded: { FileManager.default.fileExists(atPath: verified.path) },
            download: { try await telling(status) { try await fetch(log: log, status: status) } },
            open: {
                try await telling(status) {
                    status(.preparing)
                    let model = try await open(folder)
                    status(.ready)
                    return model
                }
            },
            release: { Memory.clearCache() })
    }

    private static func telling<T: Sendable>(
        _ status: @Sendable (ModelStatus) -> Void, _ work: () async throws -> T
    ) async throws -> T {
        do {
            return try await work()
        } catch {
            status(.failed)
            throw error
        }
    }

    private static func fetch(
        log: @escaping @Sendable (String) -> Void,
        status: @escaping @Sendable (ModelStatus) -> Void
    ) async throws {
        log("downloading S1-mini by Superwhisper, 645 MB")
        // No second copy in a shared cache. Not offline on a network that macOS calls expensive.
        let hub = HubApi(downloadBase: models, cache: nil, useOfflineMode: false)
        status(.downloading(0))
        // The small files first, then the weights alone, whose own progress is then that of the download.
        _ = try await hub.snapshot(
            from: S1Mini.repository, revision: S1Mini.revision,
            matching: ["*.json", "*.jinja", "README.md"])
        let tenths = Tenths()
        _ = try await hub.snapshot(
            from: S1Mini.repository, revision: S1Mini.revision, matching: [S1Mini.weights]
        ) { progress in
            status(.downloading(progress.fractionCompleted))
            if let tenth = tenths.next(progress.fractionCompleted) { log("S1-mini: \(tenth * 10)%") }
        }
        status(.preparing)
        let weights = folder.appending(path: S1Mini.weights)
        guard try checksum(of: weights) == S1Mini.checksum else {
            try FileManager.default.removeItem(at: folder)
            throw ServiceError(description: "the S1-mini download is damaged and was removed")
        }
        try Data().write(to: verified)
        log("S1-mini downloaded")
    }

    static func checksum(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let part = try handle.read(upToCount: 1 << 20), !part.isEmpty {
            hash.update(data: part)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Loads the model and answers once, because the first answer is slow.
    static func open(_ folder: URL) async throws -> Loaded {
        let container = try await loadModelContainer(from: folder, using: Loader())
        let model: Loaded = { dictation in
            // A new session each time, so that no dictation is seen with another.
            let session = ChatSession(
                container, instructions: S1Mini.instructions,
                generateParameters: GenerateParameters(
                    maxTokens: S1Mini.maxTokens(for: dictation), temperature: 0),
                additionalContext: ["enable_thinking": false])
            return try await session.respond(to: S1Mini.message(dictation))
        }
        _ = try await model("hello")
        return model
    }

    /// Says each tenth of a download once.
    private final class Tenths: @unchecked Sendable {
        private let lock = NSLock()
        private var said = 0

        func next(_ fraction: Double) -> Int? {
            lock.withLock {
                let tenth = Int(fraction * 10)
                guard tenth > said else { return nil }
                said = tenth
                return tenth
            }
        }
    }
}

/// MLX asks for a tokenizer in its own shape; this is swift-transformers' in that shape.
private struct Loader: TokenizerLoader {
    func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
        Adapter(base: try await AutoTokenizer.from(modelFolder: directory))
    }
}

private struct Adapter: MLXLMCommon.Tokenizer {
    let base: any Tokenizers.Tokenizer

    func encode(text: String, addSpecialTokens: Bool) -> [Int] {
        base.encode(text: text, addSpecialTokens: addSpecialTokens)
    }

    func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
        base.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
    }

    func convertTokenToId(_ token: String) -> Int? { base.convertTokenToId(token) }
    func convertIdToToken(_ id: Int) -> String? { base.convertIdToToken(id) }
    var bosToken: String? { base.bosToken }
    var eosToken: String? { base.eosToken }
    var unknownToken: String? { base.unknownToken }

    func applyChatTemplate(
        messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
        additionalContext: [String: any Sendable]?
    ) throws -> [Int] {
        try base.applyChatTemplate(messages: messages, tools: tools, additionalContext: additionalContext)
    }
}
