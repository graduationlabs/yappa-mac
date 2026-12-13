import Foundation
import Testing
import YappaCore

@testable import yappa

private func flow(_ answers: [String]) -> SetupFlow {
    var left = answers
    return SetupFlow(read: { left.isEmpty ? nil : left.removeFirst() }, write: { _ in })
}

@Test func returnKeepsEveryCurrentAnswer() throws {
    var config = Config()
    config.pill.position = .floating
    config.review = true
    let result = try flow(Array(repeating: "", count: 12)).run(SetupFlow.Part.allCases, on: config)
    #expect(result == config)
}

@Test func answersChangeTheConfigAndBadOnesAreAskedAgain() throws {
    let answers = ["2", "y", "nonsense", "control+space", "9", "3", "yes", "n", "2", "4", "-1", "70"]
    let result = try flow(answers).run(SetupFlow.Part.allCases, on: Config())
    #expect(result.speech.model == .apple)
    #expect(result.cleanup.enabled && result.review && !result.numbers)
    #expect(result.shortcut.key == "control+space" && result.shortcut.mode == .tap)
    #expect(result.pill.position == .bottom && result.pill.color == .pastelSienna)
    #expect(result.stats.typingWPM == 70)
}

@Test func aPartChangesOnlyItsOwnSettings() throws {
    let result = try flow(["3"]).run([.position], on: Config())
    var expected = Config()
    expected.pill.position = .floating
    #expect(result == expected)
}

@Test func anEndedInputChangesNothing() {
    #expect(throws: SetupFlow.Ended.self) { try flow([]).run([.review], on: Config()) }
}

@MainActor @Test func theWalkthroughOpensAtFirstRunOnly() throws {
    // Registered values stay in memory, so the test leaves no settings file behind.
    let defaults = try #require(UserDefaults(suiteName: "yappa-tests"))
    #expect(WalkthroughView.isNeeded(defaults))
    defaults.register(defaults: ["walkthrough.shown": true])
    #expect(!WalkthroughView.isNeeded(defaults))
}

@Test func theAutoStopNoteFollowsTheWayOfRecording() {
    var shortcut = Config().shortcut
    #expect(shortcut.autoStopNote == "When tapped on, after 7 s of silence")
    shortcut.mode = .tap
    #expect(shortcut.autoStopNote == "After 7 s of silence")
    shortcut.silenceTimeout = 0
    #expect(shortcut.autoStopNote == "You stop it yourself")
    shortcut.mode = .hold
    #expect(shortcut.autoStopNote == "Not used: letting go stops")
}
