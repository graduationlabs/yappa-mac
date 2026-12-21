import AppKit
import Foundation
import YappaCore

/// Ties the shortcut to the microphone, the silence timeout, the speech model and the field the words go to.
@MainActor
final class Dictation {
    /// One press-to-finish recording.
    @MainActor
    private final class Session {
        let audio: AsyncStream<[Float]>.Continuation
        var cancelled = false
        var heardSpeech = false
        /// What kind of app the words are for, and how long the talking took. For the stats.
        let app: AppType
        let started: TimeInterval
        var lastSpeech: TimeInterval
        var seconds = 0.0
        /// Whether to clean the words up. The cleanup key changes it, for this dictation only.
        var cleanup: Bool
        /// Whether the words are to be read over first. The review key changes it.
        var review = false
        /// Its words are still to be read over, so nothing else may start.
        var awaitsReview = false
        /// Goes back to the field that had the keyboard when this began.
        var goBack: @MainActor () async -> Void = {}

        init(
            _ audio: AsyncStream<[Float]>.Continuation, app: AppType, started: TimeInterval, cleanup: Bool
        ) {
            self.cleanup = cleanup
            self.audio = audio
            self.app = app
            self.started = started
            lastSpeech = started
        }
    }

    private var router: KeyRouter
    private var timeout: TimeInterval
    private var engine: any SpeechEngine
    private var speechModel: Config.Speech.Model
    /// The name dictionary, read for each dictation so that changes to it apply at once.
    private let names: @MainActor () -> NameDictionary
    private let microphone: any Listening
    private var sounds: Bool
    private var numbers: Bool
    private var cleans: Bool
    private var cleanup: Cleanup?
    private var cleanupModel: Config.Cleanup.Model
    private let cleanupModels: (@MainActor (Config.Cleanup.Model) -> any CleanupModel)?
    private let cleanupLimit: Duration?
    private let speechStatus: @MainActor (ModelStatus) -> Void
    /// Shows where the download is offered.
    private let offerDownload: @MainActor () -> Void
    private var speechMissing = false
    private let player: @MainActor (Sound) -> Void
    private let record: @MainActor (StatsEntry) -> Void
    private var history: Config.History
    private let recordHistory: @MainActor (HistoryEntry, Int) -> Void
    private let frontApp: @MainActor () -> String?
    private let pill: PillPanel
    private var reviews: Bool
    private let reviewer: @MainActor (String) async -> String?
    private let remember: @MainActor () -> @MainActor () async -> Void
    /// Nil learns nothing.
    private let learner: Learner?
    private let selection: SelectionReader
    private var detector: SpeechDetector?
    private var session: Session?
    /// The newest dictation, which alone may say something in the pill.
    private var latest: Session?
    private let inserter: Inserter
    private(set) var work: Task<Void, Never>?
    /// The newest words, to be pasted again if they did not arrive. In memory only: never saved or logged.
    var lastText: String?

    /// `play` has no default, so that nothing makes a noise unless it is meant to. Nothing is recorded
    /// unless `record` says where, and nothing is cleaned up unless `cleanupModels` says with what.
    init(
        config: Config, pill: PillPanel, inserter: Inserter = Inserter(),
        microphone: any Listening = Microphone(), engine: (any SpeechEngine)? = nil,
        cleanupModels: (@MainActor (Config.Cleanup.Model) -> any CleanupModel)? = nil,
        cleanupLimit: Duration? = nil,
        speechStatus: @escaping @MainActor (ModelStatus) -> Void = { _ in },
        offerDownload: @escaping @MainActor () -> Void = {},
        record: @escaping @MainActor (StatsEntry) -> Void = { _ in },
        recordHistory: @escaping @MainActor (HistoryEntry, Int) -> Void = { _, _ in },
        names: @escaping @MainActor () -> NameDictionary = { NameDictionary() },
        frontApp: @escaping @MainActor () -> String? = {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        },
        review: (@MainActor (String) async -> String?)? = nil,
        remember: @escaping @MainActor () -> @MainActor () async -> Void = { {} },
        learner: Learner? = nil, selection: SelectionReader = SelectionReader(),
        play: @escaping @MainActor (Sound) -> Void
    ) throws {
        reviews = config.review
        reviewer = review ?? { await pill.review($0) }
        self.remember = remember
        self.learner = learner
        self.selection = selection
        self.pill = pill
        self.inserter = inserter
        self.microphone = microphone
        sounds = config.sounds
        numbers = config.numbers
        cleans = config.cleanup.enabled
        cleanupModel = config.cleanup.model
        self.cleanupModels = cleanupModels
        self.cleanupLimit = cleanupLimit
        cleanup = cleanupModels.map { Cleanup(model: $0(config.cleanup.model), limit: cleanupLimit) }
        player = play
        self.record = record
        history = config.history
        self.recordHistory = recordHistory
        self.names = names
        speechModel = config.speech.model
        self.frontApp = frontApp
        router = try KeyRouter(config: config)
        timeout = TimeInterval(config.shortcut.silenceTimeout)
        self.speechStatus = speechStatus
        self.offerDownload = offerDownload
        self.engine = engine ?? makeSpeechEngine(config.speech.model, status: Self.onMain(speechStatus))
    }

    /// Takes on settings changed while running.
    func apply(_ config: Config) {
        sounds = config.sounds
        numbers = config.numbers
        let wasCleaning = cleans
        cleans = config.cleanup.enabled
        if config.cleanup.model != cleanupModel {
            cleanupModel = config.cleanup.model
            cleanup = cleanupModels.map { Cleanup(model: $0(cleanupModel), limit: cleanupLimit) }
            if cleans { prepareCleanup() }
        } else if cleans && !wasCleaning {
            prepareCleanup()
        }
        reviews = config.review
        history = config.history
        timeout = TimeInterval(config.shortcut.silenceTimeout)
        // Not in the middle of a dictation, whose key would then be forgotten.
        if !router.isRecording, let router = try? KeyRouter(config: config) { self.router = router }
        pill.move(
            to: config.pill.position, palette: config.pill.color,
            shortcut: config.shortcut, glassOpacity: config.pill.glassOpacity)
        if config.speech.model != speechModel, !router.isRecording {
            speechModel = config.speech.model
            engine = makeSpeechEngine(speechModel, status: Self.onMain(speechStatus))
            Task { await loadEngine() }
        }
    }

    func loadModels() async {
        await loadDetector()
        await loadEngine()
        if cleans { prepareCleanup() }
    }

    private func loadDetector() async {
        guard detector == nil else { return }
        do {
            detector = try await SpeechDetector()
            log("speech detection ready")
        } catch is ModelNotDownloaded {
            log("speech detection is not downloaded")
        } catch {
            log("speech detection failed to load, so silence will not end a dictation: \(error)")
        }
    }

    /// The user asked for the speech model, and the small model that hears silence with it.
    func downloadSpeech() {
        speechStatus(.downloading(0))
        let engine = self.engine
        Task {
            do {
                if !SpeechDetector.isDownloaded { try await SpeechDetector.download() }
                try await engine.download()
                await loadDetector()
                await loadEngine()
            } catch {
                speechStatus(.failed)
                log("speech model failed to download: \(error)")
            }
        }
    }

    /// The user asked for the cleanup model.
    func downloadCleanup() {
        guard let cleanup else { return }
        Task {
            do {
                try await cleanup.download()
            } catch {
                log("the cleanup model failed to download: \(error)")
            }
        }
    }

    /// Alongside whatever else is going on. A failure is tried again with the next dictation.
    private func prepareCleanup() {
        guard let cleanup else { return }
        Task {
            do {
                try await cleanup.prepare()
            } catch {
                log("the cleanup model is not ready: \(error)")
            }
        }
    }

    private func loadEngine() async {
        do {
            try await engine.load()
            guard SpeechDetector.isDownloaded else {
                speechMissing = true
                speechStatus(.needed)
                return
            }
            speechMissing = false
            speechStatus(.ready)
            log("speech model ready")
        } catch is ModelNotDownloaded {
            speechMissing = true
            speechStatus(.needed)
            log("speech model is not downloaded")
        } catch {
            speechStatus(.failed)
            log("speech model failed to download or load: \(error)")
        }
    }

    /// For what models report from elsewhere, in the order they report it.
    static func onMain(_ report: @escaping @MainActor (ModelStatus) -> Void)
        -> @Sendable (ModelStatus) -> Void
    {
        { status in DispatchQueue.main.async { MainActor.assumeIsolated { report(status) } } }
    }

    var isRecording: Bool { router.isRecording }

    /// Returns whether to hide the key from the focused app.
    func handle(_ input: KeyInput) -> Bool {
        // Timed by when the key moved: handled late, a tap would look like a hold that was let go.
        let result = router.handle(input, at: input.time ?? now)
        if let action = result.action {
            perform(action)
            // Only Esc is answered. A press that turns out to be typing is cancelled too, and must not chime.
            if action == .cancel && input.code == 53 {
                play(.finish)
                if let latest { record(StatsEntry(app: latest.app, cancelled: true)) }
            }
        }
        if result.pasteLast { pasteLast() }
        if result.addWord { addWord() }
        return result.swallow
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private func perform(_ action: Recording.Action) {
        log("\(action)")
        switch action {
        case .start: start()
        case .finish:
            stop()
            // Says at once that the microphone is off, however long the words take.
            play(.finish)
        case .cancel:
            session?.cancelled = true
            stop()
            pill.close()
        case .toggleCleanup:
            guard let session else { break }
            session.cleanup.toggle()
            if session.cleanup { prepareCleanup() }
            pill.cleanup(session.cleanup)
        case .toggleReview:
            guard let session else { break }
            session.review.toggle()
            pill.review(on: session.review)
        }
    }

    private func start() {
        // One at a time: the key brings the keyboard back to the words that are waiting.
        if pill.isReviewing || latest?.awaitsReview == true {
            router.reset()
            pill.focusReview()
            return
        }
        if speechMissing {
            router.reset()
            pill.say(.noModel)
            play(.alert)
            offerDownload()
            return
        }
        if inserter.target() == .password {
            router.reset()
            pill.say(.password)
            play(.alert)
            log("password field, not recording")
            return
        }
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
        let session = Session(
            continuation, app: AppType(bundleID: frontApp()), started: now, cleanup: cleans)
        session.review = reviews
        session.goBack = remember()
        self.session = session
        latest = session
        pill.open()
        play(.start)
        log("microphone on")
        if session.cleanup { prepareCleanup() }
        var timer = SilenceTimer(timeout: timeout, start: now)
        var window = StartSoundWindow(sounds: sounds)
        let previous = work
        work = Task {
            // However it ends, the next dictation may then start.
            defer { session.awaitsReview = false }
            // The one before may still be transcribing; this one's audio waits in the stream.
            await previous?.value
            do {
                await detector?.reset()
                // Shown in the pill and never logged. Words that arrive late, for a dictation that is over,
                // are dropped.
                try await engine.start { text in
                    Task { @MainActor in
                        guard self.session === session else { return }
                        self.speechStatus(.ready)
                        self.pill.hear(text)
                    }
                }
                for await captured in stream {
                    let samples = window.after(captured)
                    if !samples.isEmpty { await engine.feed(samples) }
                    guard let detector, self.session === session else { continue }
                    if try await detector.hears(samples) {
                        session.heardSpeech = true
                        session.lastSpeech = now
                        timer.speech(at: now)
                    }
                    if self.session === session, timer.expired(at: now), let action = router.silence(at: now)
                    {
                        log("\(Int(timeout)) seconds of silence")
                        perform(action)
                        // The wait that ended it was not talking.
                        session.seconds = session.lastSpeech - session.started
                    }
                }
                if session.cancelled {
                    await engine.cancel()
                } else if detector != nil && !session.heardSpeech {
                    await engine.cancel()
                    log("no speech heard")
                    endEmpty(session)
                } else {
                    await deliver(try await engine.finish(), of: session)
                }
            } catch {
                await engine.cancel()
                log("transcription failed: \(error)")
                close(after: session)
            }
        }
    }

    private func stop() {
        microphone.stop()
        if let session { session.seconds = now - session.started }
        if let session { session.awaitsReview = session.review && !session.cancelled }
        session?.audio.finish()
        session = nil
        log("microphone off")
    }

    private func deliver(_ text: String, of session: Session) async {
        guard !text.isEmpty else {
            log("no text")
            endEmpty(session)
            return
        }
        var written = numbers ? await Self.withDigits(text) : text
        var entry = StatsEntry(app: session.app, seconds: session.seconds)
        if session.cleanup {
            switch await cleanUp(written, of: session) {
            case .cleaned(let cleaned):
                written = cleaned
                entry.cleanupRan = true
            case .failed(let reason):
                log("cleanup failed: \(reason)")
                entry.cleanupRan = true
                entry.cleanupFailed = true
            case .skipped(let reason):
                log("cleanup skipped: \(reason)")
            }
        }
        if session.review && latest === session {
            // Known names are put right first, so that they are not corrected by hand again.
            let shown = names().replace(in: written)
            guard let edited = await reviewer(shown), !edited.isEmpty else {
                log("review discarded")
                await session.goBack()
                record(StatsEntry(app: session.app, cancelled: true))
                return
            }
            written = edited
            await session.goBack()
        } else {
            // After cleanup, which may have changed a spelling.
            written = names().replace(in: written)
        }
        lastText = written
        entry.words = written.split(whereSeparator: \.isWhitespace).count
        record(entry)
        if history.enabled, !written.isEmpty {
            let historyEntry = HistoryEntry(text: written, appType: session.app, seconds: entry.seconds)
            recordHistory(historyEntry, history.keepDays)
        }
        await insert(written, for: session, cleanupFailed: entry.cleanupFailed)
    }

    private func cleanUp(_ text: String, of session: Session) async -> Cleanup.Outcome {
        guard let cleanup else { return .skipped("there is no cleanup model") }
        if latest === session { pill.clean(text) }
        return await cleanup.run(text)
    }

    /// Away from the main thread: loading a language's rules takes a moment.
    @concurrent private static func withDigits(_ text: String) async -> String {
        Numbers.written(text)
    }

    private func add(_ names: [WordLearning.Learned], to learner: Learner) throws {
        // A file that cannot be read is left alone, not written over.
        var dictionary = try NameDictionary.load(from: learner.dictionary)
        for name in names { dictionary.add(name.spelled, heard: name.heard) }
        try dictionary.save(to: learner.dictionary)
        log("added \(names.count) to the name dictionary")
    }

    /// Adds the selected name, or the names put right in a selected sentence, matched to the last dictation.
    func addWord() {
        if pill.isReviewing { return pill.focusReview() }
        guard let learner else { return }
        if inserter.target() == .password {
            pill.say(.password)
            play(.alert)
            log("password field, not reading the selection")
            return
        }
        let previous = work
        work = Task {
            // A dictation that is still on its way is the last one.
            await previous?.value
            let selected = await selection.read() ?? ""
            let names = WordLearning.learned(
                from: selected, after: lastText ?? "", isOrdinary: learner.isOrdinary)
            guard let first = names.first else {
                log("no name selected")
                // More than a name was selected and held nothing new. A copied line means nothing was selected.
                let read = !selected.isEmpty && selected.last?.isNewline != true
                let message: PillContent.Message =
                    read && WordLearning.name(from: selected) == nil ? .noNames : .selectWord
                if !router.isRecording { pill.say(message) }
                return
            }
            do {
                try add(names, to: learner)
            } catch {
                log("could not save the name dictionary")
                play(.alert)
                return
            }
            guard !router.isRecording else { return }
            pill.say(
                names.count == 1
                    ? .added(first.spelled, heard: first.heard) : .addedSeveral(names.map(\.spelled)))
        }
    }

    func pasteLast() {
        if pill.isReviewing { return pill.focusReview() }
        if inserter.target() == .password {
            pill.say(.password)
            play(.alert)
            log("password field, not pasting")
            return
        }
        let current = latest
        let previous = work
        work = Task {
            // A dictation that is still on its way is the last one.
            await previous?.value
            guard let lastText else { return log("nothing to paste yet") }
            // Nothing was recorded, so this is the only sound there is to say it happened.
            await insert(lastText, for: current, sound: .finish)
        }
    }

    /// Puts the words in and says how that went, unless a newer dictation has taken the pill.
    private func insert(
        _ text: String, for session: Session?, cleanupFailed: Bool = false, sound: Sound? = nil
    ) async {
        let words = text.split(whereSeparator: \.isWhitespace).count
        await inserter.insert(text) { inserted in
            log(inserted ? "inserted \(words) words" : "left \(words) words on the clipboard")
            guard latest === session else { return }
            // Where the words are matters more than how they read.
            pill.say(!inserted ? .copied : cleanupFailed ? .cleanupFailed : .inserted)
            if cleanupFailed { play(.alert) } else if let sound { play(sound) }
        }
    }

    private func play(_ sound: Sound) {
        if sounds { player(sound) }
    }

    /// Ends a dictation that has nothing to put in.
    private func endEmpty(_ session: Session) {
        guard latest === session else { return }
        pill.close()
    }

    /// Closes the pill, unless a newer dictation is using it.
    private func close(after session: Session) {
        if latest === session { pill.close() }
    }

    /// Goes to the service log. Audio and text are never logged.
    func log(_ message: String) {
        FileHandle.standardError.write(Data("\(Date.now.formatted(.iso8601)) \(message)\n".utf8))
    }
}
