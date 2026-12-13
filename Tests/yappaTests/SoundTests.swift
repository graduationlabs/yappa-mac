import AppKit
import Testing
import YappaCore

@testable import yappa

@Test(arguments: zip(Sound.allCases, [570, 680, 620]))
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

/// A microphone that hears nothing.
private final class Silent: Listening {
    func start(onSamples: @escaping @Sendable ([Float]) -> Void) throws {}
    func stop() {}
}

/// A speech model that always hears the same words.
private actor Fixed: SpeechEngine {
    let words: String
    init(_ words: String) { self.words = words }
    func load() {}
    func start(onPartial: @escaping @Sendable (String) -> Void) {}
    func feed(_ samples: [Float]) {}
    func finish() -> String { words }
    func cancel() {}
}

/// A dictation into a text field, with nothing real behind it, and a note of the sounds it asks for.
@MainActor
private final class Rig {
    var played: [Sound] = []
    private let desk = Desk()
    private let panel = PillPanel(position: .bottom) { true }
    private var dictation: Dictation!

    init(hears words: String = "see you Friday", sounds: Bool = true) throws {
        _ = NSApplication.shared
        var config = Config()
        config.sounds = sounds
        dictation = try Dictation(
            config: config, pill: panel, inserter: desk.inserter(into: .textField), microphone: Silent(),
            engine: Fixed(words)
        ) { [unowned self] in played.append($0) }
    }

    /// Presses and releases the dictation key.
    func tap() {
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61, pressed: true))
        _ = dictation.handle(KeyInput(.modifiersChanged, code: 61))
    }

    func escape() {
        _ = dictation.handle(KeyInput(.down, code: 53))
    }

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

@MainActor @Test func cancellingIsSilent() async throws {
    let rig = try Rig()
    rig.tap()
    rig.escape()
    await rig.done()
    #expect(rig.played == [.start])
}

@MainActor @Test func nothingToInsertIsSilent() async throws {
    let rig = try Rig(hears: "")
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start])
}

@MainActor @Test func aDictationThatANewerOneOvertookEndsWithoutASound() async throws {
    let rig = try Rig()
    rig.tap()
    rig.tap()
    // The next one starts before the first has been put in.
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played == [.start, .start, .finish])
}

@MainActor @Test func soundsCanBeTurnedOff() async throws {
    let rig = try Rig(sounds: false)
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.played.isEmpty)
    #expect(try Config(yaml: "sounds: false").sounds == false)
}

@Test func theSpeechDetectorWaitsOutTheStartSound() {
    var window = StartSoundWindow(sounds: true)
    let piece = [Float](repeating: 0.5, count: 5_000)
    #expect((0..<4).map { _ in window.after(piece).count } == [0, 0, 3_000, 5_000])
    var quiet = StartSoundWindow(sounds: false)
    #expect(quiet.after(piece) == piece, "with sounds off there is nothing to wait for")
}
