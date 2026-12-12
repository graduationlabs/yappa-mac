import FluidAudio
import Foundation
import Testing

@testable import yapper

/// The speech models are hundreds of megabytes, so they are only tested outside CI.
private let local = ProcessInfo.processInfo.environment["CI"] == nil

private func transcribe(_ engine: any SpeechEngine, _ samples: [Float]) async throws -> String {
    try await engine.start { _ in }
    // In pieces, as the microphone delivers it.
    for start in stride(from: 0, to: samples.count, by: 2_048) {
        await engine.feed(Array(samples[start..<min(start + 2_048, samples.count)]))
    }
    return try await engine.finish()
}

private func expectTheSentence(_ engine: any SpeechEngine) async throws {
    try await engine.load()
    let started = Date()
    let text = try await transcribe(engine, try spokenSamples())
    print("\(type(of: engine)) took \(Date().timeIntervalSince(started))s: \(text)")
    let lower = text.lowercased()
    for word in ["send", "report", "team", "thursday"] {
        #expect(lower.contains(word), "'\(word)' is missing from: \(text)")
    }
    #expect(try await transcribe(engine, []).isEmpty)
    #expect(try await transcribe(engine, [Float](repeating: 0, count: 800)).isEmpty)
}

@Suite(.serialized, .enabled(if: local))
struct LocalModelTests {
    @Test func parakeetTranscribes() async throws {
        try await expectTheSentence(makeSpeechEngine(.parakeet))
    }

    @Test func appleTranscribes() async throws {
        try await expectTheSentence(makeSpeechEngine(.apple))
    }

    @Test func largerParakeetTranscribes() async throws {
        try await expectTheSentence(Parakeet(version: .ultra))
    }
}

@Test func aFailedDownloadIsReported() async {
    struct Offline: Error {}
    let engine = Parakeet { throw Offline() }
    await #expect(throws: Offline.self) { try await engine.load() }
    await #expect(throws: Offline.self) { try await engine.start { _ in } }
}

@Test func loadsThatOverlapDownloadOnce() async {
    struct Offline: Error {}
    actor Counter {
        var value = 0
        func add() { value += 1 }
    }
    let downloads = Counter()
    let engine = Parakeet {
        await downloads.add()
        try await Task.sleep(for: .milliseconds(200))
        throw Offline()
    }
    async let first: Void? = try? engine.load()
    async let second: Void? = try? engine.load()
    _ = await (first, second)
    #expect(await downloads.value == 1)
}
