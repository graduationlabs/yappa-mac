import Foundation
import Testing
import YappaCore

@testable import yappa

/// Counts what S1-mini is asked to do, in place of the download and the model.
private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var all: [String] = []

    var list: [String] { lock.withLock { all } }
    var downloaded: Bool { list.contains("download") }
    func add(_ call: String) { lock.withLock { all.append(call) } }
}

private func fake(_ calls: Calls, idle: Duration = .seconds(60)) -> S1MiniCleanup {
    S1MiniCleanup(
        isDownloaded: { calls.downloaded },
        download: { calls.add("download") },
        open: {
            calls.add("load")
            return { piece in
                calls.add("clean")
                return piece.uppercased()
            }
        },
        release: { calls.add("unload") }, idle: idle)
}

@Test func s1MiniIsAskedAsItWasEvaluated() {
    #expect(
        S1Mini.message("hi there")
            == "[Styling: semi-formal] [Structure: lists] [Context: general]\nhi there")
    #expect(S1Mini.maxTokens(for: String(repeating: "a", count: 300)) == 250)
}

@Test func longDictationsAreSplitAtSentenceEnds() {
    #expect(S1Mini.pieces(of: "One. Two.") == ["One. Two."])
    #expect(
        S1Mini.pieces(of: "One two three. Four five six. Seven.", length: 20)
            == ["One two three.", "Four five six.", "Seven."])
    #expect(S1Mini.joined(["One.", "Two."]) == "One. Two.")
    #expect(S1Mini.joined(["Buy:\n- milk", "Then go."]) == "Buy:\n- milk\nThen go.")
}

@Test func theTimeLimitGrowsWithTheDictation() {
    #expect(Cleanup.limit(for: "a few words") == .seconds(5))
    #expect(Cleanup.limit(for: String(repeating: "word ", count: 500)) == .seconds(15))
}

@Test func s1MiniIsDownloadedAndLoadedOnce() async throws {
    let calls = Calls()
    let model = fake(calls)
    #expect(model.unavailable != nil)
    try await model.prepare()
    await #expect(throws: ModelNotDownloaded.self) { try await model.clean("hello") }
    #expect(calls.list == [], "nothing is downloaded unasked")
    async let first: Void = model.download()
    async let second: Void = model.download()
    _ = try await (first, second)
    #expect(model.unavailable == nil)
    #expect(try await model.clean("hello") == "HELLO")
    #expect(calls.list == ["download", "load", "clean"])
}

@Test func s1MiniIsUnloadedWhenIdleAndLoadedAgain() async throws {
    let calls = Calls()
    let model = fake(calls, idle: .milliseconds(20))
    try await model.download()
    try await model.prepare()
    while await model.isLoaded { try await Task.sleep(for: .milliseconds(10)) }
    _ = try await model.clean("hello")
    #expect(calls.list.prefix(5) == ["download", "load", "unload", "load", "clean"])
}

@Test func theWeightsAreCheckedBySHA256() throws {
    let file = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: file) }
    try Data("abc".utf8).write(to: file)
    #expect(
        try S1MiniCleanup.checksum(of: file)
            == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
}
