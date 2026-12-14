import AVFoundation
import Testing
import YappaCore

@testable import yappa

@Test func silenceTimeoutRestartsWithSpeech() {
    var timer = SilenceTimer(timeout: 10, start: 100)
    #expect(!timer.expired(at: 109.9))
    #expect(timer.expired(at: 110))
    timer.speech(at: 108)
    #expect(!timer.expired(at: 117.9))
    #expect(timer.expired(at: 118))
}

@Test func zeroTurnsTheTimeoutOff() {
    #expect(!SilenceTimer(timeout: 0, start: 0).expired(at: 1_000_000))
}

@Test func silenceEndsOnlyATappedDictation() {
    var tapped = Recording(mode: .auto)
    _ = tapped.handle(.shortcutDown, at: 0)
    #expect(tapped.handle(.silence, at: 0.2) == nil, "the shortcut is still down")
    _ = tapped.handle(.shortcutUp, at: 0.25)
    #expect(tapped.handle(.silence, at: 11) == .finish)
    #expect(!tapped.isRecording)

    var held = Recording(mode: .hold)
    _ = held.handle(.shortcutDown, at: 0)
    #expect(held.handle(.silence, at: 60) == nil)
    #expect(held.isRecording)
}

/// Speech made by the Mac's own voice, as 16 kHz mono samples.
func spokenSamples() throws -> [Float] {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: file) }
    let say = Process()
    say.executableURL = URL(filePath: "/usr/bin/say")
    say.arguments = [
        "-o", file.path, "--data-format=LEF32@16000",
        "Please send the report to the team on Thursday afternoon.",
    ]
    try say.run()
    say.waitUntilExit()
    let audio = try AVAudioFile(forReading: file)
    let buffer = try #require(
        AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)))
    try audio.read(into: buffer)
    let channel = try #require(buffer.floatChannelData?[0])
    return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
}

/// Runs the real speech detection model outside CI, downloading it if needed.
@Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
func speechIsToldFromSilenceAndNoise() async throws {
    if !SpeechDetector.isDownloaded { try await SpeechDetector.download() }
    let detector = try await SpeechDetector()
    let silence = [Float](repeating: 0, count: 48_000)
    var generator = SystemRandomNumberGenerator()
    let noise = silence.map { _ in Float.random(in: -0.05...0.05, using: &generator) }

    #expect(try await detector.hears(silence) == false)
    await detector.reset()
    #expect(try await detector.hears(noise) == false)
    await detector.reset()
    let speech = try spokenSamples()
    #expect(speech.count > 16_000, "the Mac produced no audio")
    #expect(try await detector.hears(speech))
}
