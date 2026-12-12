import FluidAudio

/// Tells speech from silence and noise, with the Silero model.
actor SpeechDetector {
    private let manager: VadManager
    private var state: VadStreamState
    private var pending: [Float] = []

    /// Downloads the model the first time.
    init() async throws {
        manager = try await VadManager()
        state = .initial()
    }

    /// Forgets the previous dictation.
    func reset() {
        state = .initial()
        pending = []
    }

    /// Returns whether speech was heard in this audio (16 kHz mono).
    func hears(_ samples: [Float]) async throws -> Bool {
        pending += samples
        var speech = false
        while pending.count >= VadManager.chunkSize {
            let chunk = Array(pending.prefix(VadManager.chunkSize))
            pending.removeFirst(VadManager.chunkSize)
            let result = try await manager.processStreamingChunk(chunk, state: state)
            state = result.state
            speech = speech || state.triggered
        }
        return speech
    }
}
