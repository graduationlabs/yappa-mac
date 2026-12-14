import AVFoundation
import FluidAudio
import Speech
import YappaCore

/// One speech model. Audio is 16 kHz mono; a dictation is `start`, `feed`…, then `finish` or `cancel`.
protocol SpeechEngine: Actor {
    /// Loads the model. It never downloads: a missing model is `ModelNotDownloaded`.
    func load() async throws
    /// Only ever on the user's say-so.
    func download() async throws
    func start(onPartial: @escaping @Sendable (String) -> Void) async throws
    func feed(_ samples: [Float]) async
    func finish() async throws -> String
    func cancel() async
}

extension SpeechEngine {
    func download() async throws {}
}

func makeSpeechEngine(
    _ model: Config.Speech.Model, status: @escaping @Sendable (ModelStatus) -> Void = { _ in }
) -> any SpeechEngine {
    switch model {
    // Not the smaller Redux download: on the Neural Engine it took 1.8 GB of memory and 11 s to load.
    case .parakeet: Parakeet(version: .ultra, status: status)
    case .apple: AppleSpeech(status: status)
    }
}

/// Parakeet on the Neural Engine. It is not a streaming model, but it is fast enough to transcribe
/// the growing recording again and again for the live text.
actor Parakeet: SpeechEngine {
    typealias Loader = @Sendable () async throws -> AsrModels

    private let loader: Loader
    private var fetch: @Sendable () async throws -> Void = {}
    private var manager: AsrManager?
    private var loading: Task<Void, any Error>?
    private var samples: [Float] = []
    private var preview: Task<Void, Never>?

    init(version: AsrModelVersion, status: @escaping @Sendable (ModelStatus) -> Void = { _ in }) {
        let folder = ModelStorage.parakeetDirectory
        loader = {
            guard AsrModels.modelsExist(at: folder, version: version) else { throw ModelNotDownloaded() }
            return try await AsrModels.load(from: folder, version: version)
        }
        fetch = {
            status(.downloading(0))
            _ = try await AsrModels.download(to: folder, version: version) { progress in
                switch progress.phase {
                case .listing: status(.downloading(0))
                case .downloading: status(.downloading(progress.fractionCompleted))
                case .compiling: status(.preparing)
                }
            }
            status(.preparing)
        }
    }

    init(download: @escaping Loader) {
        loader = download
    }

    func download() async throws {
        try await fetch()
    }

    /// A dictation that starts while the model is still loading waits for that same load.
    func load() async throws {
        let task = loading ?? Task { try await self.loadOnce() }
        loading = task
        do {
            try await task.value
        } catch {
            loading = nil  // try again next time
            throw error
        }
    }

    private func loadOnce() async throws {
        let manager = AsrManager(config: .default)
        try await manager.loadModels(try await loader())
        self.manager = manager
        // The first run prepares the model; do it now, not during the first dictation.
        _ = try await transcribe([Float](repeating: 0, count: 16_000))
    }

    func start(onPartial: @escaping @Sendable (String) -> Void) async throws {
        try await load()
        samples = []
        preview = Task {
            var previousCount = 0
            while !Task.isCancelled {
                let intervalMs =
                    switch samples.count {
                    case ..<80_000: 400
                    case ..<240_000: 1_000
                    case ..<480_000: 2_000
                    default: 5_000
                    }
                try? await Task.sleep(for: .milliseconds(intervalMs))
                guard !Task.isCancelled, samples.count >= 8_000, samples.count != previousCount else {
                    continue
                }
                previousCount = samples.count
                if let text = try? await transcribe(samples), !Task.isCancelled, !text.isEmpty {
                    onPartial(text)
                }
            }
        }
    }

    func feed(_ samples: [Float]) {
        self.samples += samples
    }

    func finish() async throws -> String {
        await stopPreview()
        defer { samples = [] }
        // Under 0.2 s is an accidental press.
        guard samples.count >= 3_200 else { return "" }
        return try await transcribe(samples)
    }

    func cancel() async {
        await stopPreview()
        samples = []
    }

    private func stopPreview() async {
        preview?.cancel()
        await preview?.value
        preview = nil
    }

    private func transcribe(_ audio: [Float]) async throws -> String {
        guard let manager else { return "" }
        // Parakeet needs at least one second of audio.
        let padded = audio + [Float](repeating: 0, count: max(0, 16_000 - audio.count))
        var state = try TdtDecoderState()
        let result = try await manager.transcribe(padded, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Apple's on-device transcriber, in the Mac's language or else US English.
actor AppleSpeech: SpeechEngine {
    private var analyzer: SpeechAnalyzer?
    private var input: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<String, any Error>?
    private var converter: AVAudioConverter?
    private var sampleCount = 0
    private let status: @Sendable (ModelStatus) -> Void

    init(status: @escaping @Sendable (ModelStatus) -> Void = { _ in }) {
        self.status = status
    }

    private let source = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

    private func makeTranscriber() async throws -> SpeechTranscriber {
        var locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current)
        if locale == nil {
            locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US"))
        }
        guard let locale else { throw ServiceError(description: "Apple speech is not available") }
        return SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
    }

    /// Whether the model is on the Mac. Downloads nothing.
    func isInstalled() async -> Bool {
        guard let transcriber = try? await makeTranscriber() else { return false }
        return await AssetInventory.status(forModules: [transcriber]) == .installed
    }

    func load() async throws {
        guard await isInstalled() else { throw ModelNotDownloaded() }
    }

    func download() async throws {
        let transcriber = try await makeTranscriber()
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            let status = self.status
            let watch = request.progress.observe(\.fractionCompleted, options: .initial) { progress, _ in
                status(.downloading(progress.fractionCompleted))
            }
            defer { watch.invalidate() }
            try await request.downloadAndInstall()
        }
    }

    func start(onPartial: @escaping @Sendable (String) -> Void) async throws {
        let transcriber = try await makeTranscriber()
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        else { throw ServiceError(description: "Apple's speech model is not installed") }
        converter = AVAudioConverter(from: source, to: format)
        converter?.primeMethod = .none
        sampleCount = 0
        let (stream, continuation) = AsyncStream<AnalyzerInput>.makeStream()
        results = Task {
            var final = ""
            for try await result in transcriber.results {
                let text = String(result.text.characters)
                if result.isFinal {
                    final += text
                    onPartial(final)
                } else {
                    onPartial(final + text)
                }
            }
            return final.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        try await analyzer.start(inputSequence: stream)
        self.analyzer = analyzer
        input = continuation
    }

    func feed(_ samples: [Float]) {
        guard let converter, !samples.isEmpty,
            let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count))
        else { return }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer {
            buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count)
        }
        let ratio = converter.outputFormat.sampleRate / source.sampleRate
        let capacity = AVAudioFrameCount(Double(samples.count) * ratio) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
        else { return }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            status.pointee = pending == nil ? .noDataNow : .haveData
            defer { pending = nil }
            return pending
        }
        guard error == nil, output.frameLength > 0 else { return }
        sampleCount += samples.count
        input?.yield(AnalyzerInput(buffer: output))
    }

    func finish() async throws -> String {
        if sampleCount < 3_200 {
            await cancel()
            return ""
        }
        input?.finish()
        try await analyzer?.finalizeAndFinishThroughEndOfInput()
        let text = try await results?.value ?? ""
        analyzer = nil
        return text
    }

    func cancel() async {
        input?.finish()
        await analyzer?.cancelAndFinishNow()
        results?.cancel()
        analyzer = nil
    }
}
