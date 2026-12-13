import AppKit
import YappaCore

/// Ties the shortcut to the microphone, the silence timeout and the speech model. Until text can be
/// typed into fields, it is left on the clipboard.
@MainActor
final class Dictation {
    /// One press-to-finish recording.
    @MainActor
    private final class Session {
        let audio: AsyncStream<[Float]>.Continuation
        var cancelled = false
        var heardSpeech = false

        init(_ audio: AsyncStream<[Float]>.Continuation) {
            self.audio = audio
        }
    }

    private var router: KeyRouter
    private let timeout: TimeInterval
    private let engine: any SpeechEngine
    private let microphone = Microphone()
    private let pill: PillPanel
    private var detector: SpeechDetector?
    private var session: Session?
    private var work: Task<Void, Never>?

    init(config: Config, pill: PillPanel) throws {
        self.pill = pill
        router = try KeyRouter(config: config)
        timeout = TimeInterval(config.shortcut.silenceTimeout)
        engine = makeSpeechEngine(config.speech.model)
    }

    func loadModels() async {
        do {
            detector = try await SpeechDetector()
            log("speech detection ready")
        } catch {
            log("speech detection failed to load, so silence will not end a dictation: \(error)")
        }
        do {
            try await engine.load()
            log("speech model ready")
        } catch {
            log("speech model failed to download or load: \(error)")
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
        case .finish: stop()
        case .cancel:
            session?.cancelled = true
            stop()
        case .toggleCleanup, .toggleStyle: break
        }
    }

    private func start() {
        let (stream, continuation) = AsyncStream<[Float]>.makeStream()
        do {
            let pill = self.pill
            try microphone.start { samples in
                continuation.yield(samples)
                let level = Glow.level(of: samples)
                Task { @MainActor in pill.hear(level: level) }
            }
        } catch {
            log("microphone failed to start: \(error)")
            return
        }
        let session = Session(continuation)
        self.session = session
        pill.open()
        log("microphone on")
        var timer = SilenceTimer(timeout: timeout, start: now)
        let previous = work
        work = Task {
            // The one before may still be transcribing; this one's audio waits in the stream.
            await previous?.value
            do {
                await detector?.reset()
                // Shown in the pill and never logged. Words that arrive late, for a dictation that is over,
                // are dropped.
                try await engine.start { text in
                    Task { @MainActor in
                        guard self.session === session else { return }
                        self.pill.hear(text)
                    }
                }
                for await samples in stream {
                    await engine.feed(samples)
                    guard let detector, self.session === session else { continue }
                    if try await detector.hears(samples) {
                        session.heardSpeech = true
                        timer.speech(at: now)
                    }
                    if self.session === session, timer.expired(at: now), let action = router.silence(at: now)
                    {
                        log("\(Int(timeout)) seconds of silence")
                        perform(action)
                    }
                }
                if session.cancelled {
                    await engine.cancel()
                } else if detector != nil && !session.heardSpeech {
                    await engine.cancel()
                    log("no speech heard")
                } else {
                    deliver(try await engine.finish())
                }
            } catch {
                await engine.cancel()
                log("transcription failed: \(error)")
            }
        }
    }

    private func stop() {
        microphone.stop()
        session?.audio.finish()
        session = nil
        pill.close()
        log("microphone off")
    }

    private func deliver(_ text: String) {
        guard !text.isEmpty else {
            log("no text")
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        log("copied \(text.split(whereSeparator: \.isWhitespace).count) words to the clipboard")
    }

    /// Goes to the service log. Audio and text are never logged.
    func log(_ message: String) {
        FileHandle.standardError.write(Data("\(Date.now.formatted(.iso8601)) \(message)\n".utf8))
    }
}
