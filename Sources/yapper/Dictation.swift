import Foundation
import YapperCore

/// Ties the shortcut to the microphone and the silence timeout. There is no transcription yet:
/// what happens is logged, and the audio is thrown away.
@MainActor
final class Dictation {
    private var router: KeyRouter
    private let timeout: TimeInterval
    private let microphone = Microphone()
    private var detector: SpeechDetector?
    private var audio: AsyncStream<[Float]>.Continuation?
    private var listening: Task<Void, Never>?
    private var heardSpeech = false

    init(config: Config) throws {
        router = try KeyRouter(config: config)
        timeout = TimeInterval(config.shortcut.silenceTimeout)
    }

    func loadDetector() async {
        do {
            detector = try await SpeechDetector()
            log("speech detection ready")
        } catch {
            log("speech detection failed to load, so silence will not end a dictation: \(error)")
        }
    }

    /// Returns whether to hide the key from the focused app.
    func handle(_ input: KeyInput) -> Bool {
        let result = router.handle(input, at: now)
        if let action = result.action { perform(action) }
        return result.swallow
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func perform(_ action: Recording.Action) {
        log("\(action)")
        switch action {
        case .start: start()
        case .finish:
            stop()
            if detector != nil && !heardSpeech { log("no speech heard") }
        case .cancel: stop()
        case .toggleCleanup, .toggleStyle: break
        }
    }

    private func start() {
        heardSpeech = false
        let (stream, continuation) = AsyncStream<[Float]>.makeStream()
        do {
            try microphone.start { continuation.yield($0) }
        } catch {
            log("microphone failed to start: \(error)")
            return
        }
        audio = continuation
        log("microphone on")
        var timer = SilenceTimer(timeout: timeout, start: now)
        let previous = listening
        listening = Task {
            await previous?.value
            guard let detector else { return }
            await detector.reset()
            for await samples in stream {
                let speech = (try? await detector.hears(samples)) ?? false
                // A newer dictation may have started while this audio was being checked.
                if Task.isCancelled { return }
                if speech {
                    heardSpeech = true
                    timer.speech(at: now)
                }
                if timer.expired(at: now), let action = router.silence(at: now) {
                    log("\(Int(timeout)) seconds of silence")
                    perform(action)
                }
            }
        }
    }

    private func stop() {
        microphone.stop()
        audio?.finish()
        audio = nil
        listening?.cancel()
        log("microphone off")
    }

    /// Goes to the service log. Audio and text are never logged.
    func log(_ message: String) {
        FileHandle.standardError.write(Data("\(Date.now.formatted(.iso8601)) \(message)\n".utf8))
    }
}
