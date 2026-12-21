import Foundation
import Testing
import YappaCore

@testable import yappa

/// Answers from a script. A nil answer takes what the question starts on, as Return does.
private final class Script: SetupScreen {
    private var answers: [String?]
    var asked: [String] = []
    var told: [String] = []

    init(_ answers: [String?] = []) { self.answers = answers }

    private func next(_ question: String) -> String? {
        asked.append(question)
        return answers.isEmpty ? nil : answers.removeFirst()
    }

    func pick(_ title: String, _ question: String, note: String?, options: [String], current: Int) -> Int {
        next(question).flatMap { answer in options.firstIndex { $0.hasPrefix(answer) } } ?? current
    }
    func confirm(_ title: String, _ question: String, note: String?, current: Bool) -> Bool {
        next(question).map { $0 == "yes" } ?? current
    }
    func ask(
        _ title: String, _ question: String, note: String?, current: String,
        problem: @escaping (String) -> String?
    ) -> String {
        var answer = next(question) ?? current
        while problem(answer) != nil { answer = next(question) ?? current }
        return answer
    }
    func tell(_ message: String) { told.append(message) }
    func warn(_ message: String) { told.append(message) }
    func wait(_ message: String, done: String, seconds: Double, until ready: @escaping () -> Bool) -> Bool {
        ready()
    }
    func swatch(_ color: UInt32) -> String { "" }
}

@Test func returnKeepsEveryCurrentAnswer() {
    var config = Config()
    config.pill.position = .floating
    config.review = true
    config.shortcut.mode = .tap
    #expect(SetupFlow(Script()).run(SetupFlow.Part.allCases, on: config) == config)
}

@Test func answersChangeTheConfigAndBadOnesAreAskedAgain() {
    let screen = Script([
        "Apple", "yes", "Apple's", "Type", "nonsense", "control+space", nil, "Tap", "yes", "no", "Bottom",
        "Pastel Sienna", "-1", "70",
    ])
    let result = SetupFlow(screen).run(SetupFlow.Part.allCases, on: Config())
    #expect(result.speech.model == .apple)
    #expect(result.cleanup.model == .apple)
    #expect(result.cleanup.enabled && result.review && !result.numbers)
    #expect(result.shortcut.key == "control+space" && result.shortcut.mode == .tap)
    #expect(result.pill.position == .bottom && result.pill.color == .pastelSienna)
    #expect(result.stats.typingWPM == 70)
}

@Test func aPartChangesOnlyItsOwnSettings() {
    let result = SetupFlow(Script(["Floating"])).run([.position], on: Config())
    var expected = Config()
    expected.pill.position = .floating
    #expect(result == expected)
}

@Test func aPressedShortcutIsTestedAndAClashSendsItBack() throws {
    let combos = [try KeyCombo("f13"), try KeyCombo("f14")]
    var left = combos
    var tested: [KeyCombo] = []
    let mac = SetupFlow.Mac(
        canReadKeys: true, capture: { left.removeFirst() },
        pressed: { combo, _ in
            tested.append(combo)
            return true
        })
    // Press one, another app reacts; press another, nothing does.
    let screen = Script(["Press", "yes", "Press", "no"])
    let result = SetupFlow(screen, mac: mac).run([.shortcut], on: Config())
    #expect(result.shortcut.key == "f14")
    #expect(tested == combos)
    #expect(screen.told.contains("Yappa saw f14."))
}

@Test func aMissingPermissionOpensSystemSettingsOrIsSkipped() {
    var opened: [SetupFlow.Permission] = []
    let mac = SetupFlow.Mac(granted: { $0 == .microphone }, openSettings: { opened.append($0) })
    let screen = Script(["Open System Settings", "Skip"])
    _ = SetupFlow(screen, mac: mac).run([.permissions], on: Config())
    #expect(opened == [.accessibility])
    #expect(screen.asked.count == 2)
}

@MainActor @Test func theWalkthroughOpensAtFirstRunOnly() throws {
    let name = "yappa-tests-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    defer {
        defaults.removePersistentDomain(forName: name)
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Preferences/\(name).plist")
        try? FileManager.default.removeItem(at: plist)
    }
    #expect(WalkthroughView.isNeeded(defaults))
    WalkthroughView.markShown(defaults)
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

@Test func aModifierKeyCanBeSetToPressTwice() {
    var tested: [Bool] = []
    let mac = SetupFlow.Mac(
        canReadKeys: true,
        pressed: { _, twice in
            tested.append(twice)
            return true
        })
    let result = SetupFlow(Script([nil, "yes", "no"]), mac: mac).run([.shortcut], on: Config())
    #expect(result.shortcut.pressTwice && result.shortcut.startsOnSecondPress)
    #expect(tested == [true])
}
