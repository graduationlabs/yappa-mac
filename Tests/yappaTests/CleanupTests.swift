import Foundation
import Testing
import YappaCore

@testable import yappa

private enum Reply: Sendable {
    case says(String)
    case fails, never
}

/// A cleanup model with a fixed reply. It notes what it was asked.
private final class FakeModel: CleanupModel, @unchecked Sendable {
    let reply: Reply
    let unavailable: String?
    private let lock = NSLock()
    private var texts: [String] = []
    private var stuck: CheckedContinuation<String, any Error>?

    init(_ reply: Reply, unavailable: String? = nil) {
        self.reply = reply
        self.unavailable = unavailable
    }

    var asked: [String] { lock.withLock { texts } }

    func clean(_ text: String) async throws -> String {
        lock.withLock { texts.append(text) }
        switch reply {
        case .says(let answer): return answer
        case .fails: throw CocoaError(.featureUnsupported)
        // Ignores cancellation, as a model call may.
        case .never: return try await withCheckedThrowingContinuation { c in lock.withLock { stuck = c } }
        }
    }

    func release() {
        lock.withLock {
            stuck?.resume(returning: "late")
            stuck = nil
        }
    }
}

private let spoken = "Um, can you send me the report, uh, before the meeting on Friday?"
private let plain = "can you send me the report, before the meeting on Friday?"

@Test(arguments: [
    ("Um, hello there.", "hello there."),
    ("I, um, think so", "I, think so"),
    ("I think so, erm.", "I think so."),
    ("Yes. Uh, no uh-huh, the umbrella", "Yes. no uh-huh, the umbrella"),
    ("Um.", ""),
])
func fillersAreRemovedByRule(text: String, result: String) {
    #expect(Cleanup.withoutFillers(text) == result)
}

@Test(arguments: [
    ("```\nHello.\n```", "Hello."),
    ("```text\nHello.\n```", "Hello."),
    ("\"\"\"\nHello.\n\"\"\"", "Hello."),
    ("\"Hello.\"", "Hello."),
    ("“Hello.”", "Hello."),
    ("\"Yes\" and \"no\"", "\"Yes\" and \"no\""),
    ("Say \"hello\"", "Say \"hello\""),
])
func wrappingAroundTheWholeAnswerIsRemoved(answer: String, result: String) {
    #expect(Cleanup.unwrapped(answer) == result)
}

@MainActor private func dictate(
    _ model: FakeModel, hears words: String = spoken, limit: Duration = .seconds(5)
)
    async throws -> Rig
{
    let rig = try Rig(hears: words, cleanup: true, model: model, limit: limit)
    rig.tap()
    rig.tap()
    await rig.done()
    return rig
}

@MainActor @Test func theAnswerIsPutInWithoutFillers() async throws {
    let model = FakeModel(.says("\"Can you send me the report before Friday's meeting?\""))
    let rig = try await dictate(model)
    #expect(model.asked == [plain])
    #expect(rig.lastText == "Can you send me the report before Friday's meeting?")
    #expect(rig.recorded.map(\.cleanupRan) == [true])
    #expect(rig.recorded.map(\.cleanupFailed) == [false])
}

@MainActor @Test(arguments: [0, 1, 2])
func afterAFailureTheUncleanedTextIsPutIn(which: Int) async throws {
    let replies: [Reply] = [.fails, .says("  "), .says(String(repeating: "and so on ", count: 30))]
    let rig = try await dictate(FakeModel(replies[which]))
    #expect(rig.lastText == spoken)
    #expect(rig.recorded.map(\.cleanupRan) == [true])
    #expect(rig.recorded.map(\.cleanupFailed) == [true])
    #expect(rig.played == [.start, .finish, .alert])
}

@MainActor @Test func aModelThatNeverAnswersIsNotWaitedFor() async throws {
    let model = FakeModel(.never)
    let rig = try await dictate(model, limit: .milliseconds(100))
    #expect(rig.lastText == spoken)
    #expect(rig.recorded.map(\.cleanupFailed) == [true])
    model.release()
}

@MainActor
@Test(arguments: [
    "Wir treffen uns um drei Uhr am Bahnhof und fahren dann zusammen nach Hause.",
    "So the deploy is done. Wir sehen uns morgen. Thanks a lot.",
    "I will join the meeting, aber ich komme ein bisschen später.",
    "Sounds good, das passt mir gut",
])
func aDictationNotAllInEnglishIsLeftAsItIs(german: String) async throws {
    let model = FakeModel(.says("changed"))
    let rig = try await dictate(model, hears: german)
    #expect(model.asked.isEmpty)
    #expect(rig.lastText == german)
    #expect(rig.recorded.map(\.cleanupRan) == [false])
}

@MainActor @Test func anUnavailableModelIsNotAsked() async throws {
    let model = FakeModel(.says("changed"), unavailable: "Apple Intelligence is off")
    let rig = try await dictate(model)
    #expect(model.asked.isEmpty)
    #expect(rig.lastText == spoken)
    #expect(rig.recorded.map(\.cleanupRan) == [false])
}

@MainActor @Test func cleanupIsSkippedWhenNothingWasHeard() async throws {
    let model = FakeModel(.says("changed"))
    let rig = try await dictate(model, hears: "")
    #expect(model.asked.isEmpty)
    #expect(rig.recorded.isEmpty)
}

@MainActor @Test(arguments: [(false, 1, true), (true, 1, false), (false, 2, false), (true, 2, true)])
func theCleanupKeyTurnsItOnOrOffForOneDictation(enabled: Bool, presses: Int, runs: Bool) async throws {
    let model = FakeModel(.says("Done."))
    let rig = try Rig(hears: spoken, cleanup: enabled, model: model)
    rig.tap()
    for _ in 0..<presses { rig.cleanupKey() }
    #expect(rig.panel.content.badge == (runs ? .cleanupOn : .cleanupOff))
    rig.tap()
    await rig.done()
    #expect(model.asked.count == (runs ? 1 : 0))
    // The next one is back to what the config says.
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(model.asked.count == (runs ? 1 : 0) + (enabled ? 1 : 0))
}

@Test func thePillKeepsTheWordsWhileTheyAreCleanedUp() {
    var pill = PillContent()
    pill.open()
    pill.clean("see you")
    pill.hear("too late")
    #expect(pill.isCleaning && pill.words == "see you")
    #expect(pill.message == .cleaning)
    pill.say(.inserted)
    #expect(!pill.isCleaning)
}

@Test func cleanupRunsAndFailuresAreCounted() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = StatsStore(file: folder.appending(path: "stats.sqlite"))
    try store.record(StatsEntry(app: .email, cleanupRan: true))
    try store.record(StatsEntry(app: .email, cleanupRan: true, cleanupFailed: true))
    let row = try #require(try store.rows().first)
    #expect(row.cleanupRuns == 2 && row.cleanupFailures == 1)
}

@MainActor
@Test(arguments: [
    "Let's meet at the Hauptbahnhof at three.",
    "Can you check the Termin for the Anmeldung next week?",
    "Send it to Aadhithya and Priyanka in Stuttgart.",
])
func aForeignNameOrWordStillLetsEnglishBeCleanedUp(english: String) async throws {
    let model = FakeModel(.says("Done."))
    let rig = try await dictate(model, hears: english)
    #expect(model.asked == [english])
    #expect(rig.lastText == "Done.")
}
