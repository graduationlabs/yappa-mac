import CoreML
import FluidAudio
import Foundation
import Hub
import YappaCore

/// Tells speech from silence and noise, with the Silero model.
actor SpeechDetector {
    private let manager: VadManager
    private var state: VadStreamState
    private var pending: [Float] = []
    private var offset = 0

    static var isDownloaded: Bool {
        FileManager.default.fileExists(
            atPath: ModelStorage.vadDirectory
                .appending(path: ModelNames.VAD.sileroVadFile).path)
    }

    /// Only ever on the user's say-so.
    static func download() async throws {
        _ = try await loadVadModel()
    }

    init() async throws {
        guard Self.isDownloaded else { throw ModelNotDownloaded() }
        let model = try await Self.loadVadModel()
        manager = VadManager(config: .default, vadModel: model)
        state = .initial()
    }

    private static func loadVadModel() async throws -> MLModel {
        let modelURL = ModelStorage.vadDirectory.appending(path: ModelNames.VAD.sileroVadFile)
        if !FileManager.default.fileExists(atPath: modelURL.path) {
            let hub = HubApi(downloadBase: ModelStorage.vadDirectory, cache: nil, useOfflineMode: false)
            let repo = Hub.Repo(id: Repo.vad.remotePath)
            let downloaded = try await hub.snapshot(
                from: repo,
                matching: ["\(ModelNames.VAD.sileroVadFile)/**"]
            )
            let source = downloaded.appending(path: ModelNames.VAD.sileroVadFile)
            try FileManager.default.createDirectory(
                at: ModelStorage.vadDirectory,
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: modelURL.path) {
                try FileManager.default.removeItem(at: modelURL)
            }
            try FileManager.default.moveItem(at: source, to: modelURL)
        }
        return try await MLModel.load(contentsOf: modelURL)
    }

    /// Forgets the previous dictation.
    func reset() {
        state = .initial()
        pending = []
        offset = 0
    }

    /// Returns whether speech was heard in this audio (16 kHz mono).
    func hears(_ samples: [Float]) async throws -> Bool {
        pending += samples
        var speech = false
        while pending.count - offset >= VadManager.chunkSize {
            let chunk = Array(pending[offset..<(offset + VadManager.chunkSize)])
            offset += VadManager.chunkSize
            let result = try await manager.processStreamingChunk(chunk, state: state)
            state = result.state
            speech = speech || state.triggered
        }
        if offset > 0, offset >= pending.count {
            pending.removeAll(keepingCapacity: true)
            offset = 0
        }
        return speech
    }
}
