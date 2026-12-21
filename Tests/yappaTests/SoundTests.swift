import AppKit
import Testing
import YappaCore

@testable import yappa

@Test(arguments: zip(Sound.allCases, [570, 680, 620, 1500]))
func eachSoundIsSoftAndFadesToSilence(sound: Sound, milliseconds: Int) {
    let samples = sound.samples.map { abs(Int($0)) }
    #expect(samples.count == Sound.rate * milliseconds / 1000)
    #expect(samples.max() == Int(0.32 * 32767))
    // The last 30 ms are all but silent: a sound that ends loud seems cut off.
    #expect(samples.suffix(Sound.rate * 30 / 1000).max()! < samples.max()! / 100)
    #expect(samples.first == 0)
}

@MainActor @Test func macOSCanPlayEverySound() {
    let speaker = Speaker()
    for sound in Sound.allCases {
        let player = speaker.sounds[sound] ?? nil
        #expect(
            player.map { abs($0.duration - Double(sound.samples.count) / Double(Sound.rate)) < 0.01 } == true)
    }
}

/// A microphone that hands over `seconds` of audio as soon as it starts.
final class Fake: Listening {
    let seconds: Double
    init(seconds: Double) { self.seconds = seconds }
    func start(onSamples: @escaping @Sendable ([Float]) -> Void) throws {
        for _ in 0..<Int(seconds * 10) { onSamples([Float](repeating: 0, count: 1_600)) }
    }
    func stop() {}
}

/// A speech model that always hears the same words.
actor Fixed: SpeechEngine {
    let words: String
    private(set) var fed = 0
    init(_ words: String) { self.words = words }
    func load() {}
    func start(onPartial: @escaping @Sendable (String) -> Void) {}
    func feed(_ samples: [Float]) { fed += samples.count }
    func finish() -> String { words }
    func cancel() {}
}

/// A dictation into a text field, with nothing real behind it, and a note of the sounds it asks for.
@MainActor
final class Rig {
    var played: [Sound] = []
    var recorded: [StatsEntry] = []
    var recordedHistory: [(HistoryEntry, Int)] = []
    /// How often the words were put up for review.
    var reviewed = 0
    /// What the review was shown.
    var shown: [String] = []
    private let desk = Desk()
    let panel = PillPanel(position: .bottom) { true }
    private var dictation: Dictation!
    let engine: Fixed

    var lastText: String? { dictation.lastText }

    init(
        hears words: String = "see you Friday", sounds: Bool = true, numbers: Bool = true,
        audio seconds: Double = 0, cleanup: Bool = false, model: (any CleanupModel)? = nil,
        limit: Duration = .seconds(5), reviews: Bool = false,
        answer: (@MainActor (String) -> String?)? = nil, learner: Learner? = nil,
        selection: SelectionReader = SelectionReader(selected: { nil }, copy: {}),
        field: InsertionTarget = .textField,
        history: Config.History = Config().history
    ) throws {
        engine = Fixed(words)
        _ = NSApplication.shared
        var config = Config()
        config.sounds = sounds
        config.numbers = numbers
        config.cleanup.enabled = cleanup
        config.review = reviews
        config.history = history
        var models: (@MainActor (Config.Cleanup.Model) -> any CleanupModel)?
        if let model { models = { _ in model } }
        dictation = try Dictation(
            config: config, pill: panel, inserter: desk.inserter(into: field),
            microphone: Fake(seconds: seconds), engine: engine,
            cleanupModels: models, cleanupLimit: limit,
            record: { [unowned self] in recorded.append($0) },
            recordHistory: { [unowned self] entry, keepDays in recordedHistory.append((entry, keepDays)) },
            names: {
                learner.flatMap { try? NameDictionary.load(from: $0.dictionary) } ?? NameDictionary()
            }, frontApp: { "com.apple.mail" },
            review: { [unowned self] text in
                reviewed += 1
                shown.append(text)
                return answer.map { $0(text) } ?? text
            },
            learner: learner, selection: selection,
            play: { [unowned self] in played.append($0) })
    }

    /// Moves the dictation key, saying when it moved.
    func key(pressed: Bool, at time: TimeInterval) {
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61, pressed: pressed, time: time))
    }

    /// Presses and releases the dictation key.
    func tap() {
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61, pressed: true))
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61))
    }

    func reviewKey() {
        _ = dictation.handle(KeyInput(.down, code: 15))
    }

    func cleanupKey() {
        _ = dictation.handle(KeyInput(.down, code: 8))
    }

    func escape() {
        _ = dictation.handle(KeyInput(.down, code: 53))
    }

    /// Holds the dictation key and types with it.
    func typeWithKey() {
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61, pressed: true))
        _ = dictation.handle(KeyInput(.down, code: 14))
    }

    /// Presses Control+Command+W.
    func addWordKey() {
        _ = dictation.handle(KeyInput(.down, code: 13, modifiers: [.control, .command]))
        _ = dictation.handle(KeyInput(.up, code: 13))
    }

    /// Waits without closing the pill, to see what it says.
    func finished() async { await dictation.work?.value }

    func done() async {
        await dictation.work?.value
        panel.close()
    }
}

@MainActor @Test func aDictationStartsAndFinishesWithASound() async throws {
    let rig = try Rig()
    rig.tap()
    #expect(rig.played == [.start])
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .finish])
}

@MainActor @Test func cancellingWithEscEndsWithASound() async throws {
    let rig = try Rig()
    rig.tap()
    rig.escape()
    await rig.done()
    #expect(rig.played == [.start, .finish])
}

@MainActor @Test func typingWithTheDictationKeyDoesNotChimeTwice() async throws {
    let rig = try Rig()
    rig.typeWithKey()
    await rig.done()
    #expect(rig.played == [.start])
}

@MainActor @Test func nothingToInsertEndsWithASound() async throws {
    let rig = try Rig(hears: "")
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .finish])
}

@MainActor @Test func theStartSoundIsNotRecorded() async throws {
    let rig = try Rig(audio: 2)
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(await rig.engine.fed == 32_000 - Int(StartSoundWindow.seconds * 16_000))

    let quiet = try Rig(sounds: false, audio: 2)
    quiet.tap()
    quiet.tap()
    await quiet.done()
    #expect(await quiet.engine.fed == 32_000)
}

@MainActor @Test func eachRecordingEndsWithASoundAndInsertingAddsNone() async throws {
    let rig = try Rig()
    rig.tap()
    rig.tap()
    // The next one starts before the first has been put in.
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .finish, .start, .finish])
}

@MainActor @Test func soundsCanBeTurnedOff() async throws {
    let rig = try Rig(sounds: false)
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played.isEmpty)
    #expect(try Config(yaml: "sounds: false").sounds == false)
}

@Test func recordingStartsAfterTheStartSound() {
    var window = StartSoundWindow(sounds: true)
    let piece = [Float](repeating: 0.5, count: 5_000)
    #expect((0..<4).map { _ in window.after(piece).count } == [0, 0, 3_000, 5_000])
    var quiet = StartSoundWindow(sounds: false)
    #expect(quiet.after(piece) == piece, "with sounds off there is nothing to wait for")
}

@MainActor @Test(arguments: [(true, "I need 25 chairs."), (false, "I need twenty five chairs.")])
func numbersAreWrittenAsDigitsUnlessTurnedOff(numbers: Bool, written: String) async throws {
    let rig = try Rig(hears: "I need twenty five chairs.", numbers: numbers)
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.lastText == written)
}

/// The first opening of the microphone takes long enough for the key to be up again before it is handled.
@MainActor @Test func aTapStaysATapWhenItIsHandledLate() async throws {
    let rig = try Rig()
    let pressed = ProcessInfo.processInfo.systemUptime - 1
    rig.key(pressed: true, at: pressed)
    rig.key(pressed: false, at: pressed + 0.1)
    #expect(rig.played == [.start], "still recording")
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .finish])
}

@MainActor @Test(arguments: [true, false])
func historyIsRecordedOnlyWhenEnabled(enabled: Bool) async throws {
    var history = Config().history
    history.enabled = enabled
    history.keepDays = 14
    let rig = try Rig(hears: "isolated history entry", history: history)
    rig.tap()
    rig.tap()
    await rig.done()
    if enabled {
        #expect(rig.recordedHistory.count == 1)
        #expect(rig.recordedHistory.first?.0.text == "isolated history entry")
        #expect(rig.recordedHistory.first?.1 == 14)
    } else {
        #expect(rig.recordedHistory.isEmpty)
    }
}
