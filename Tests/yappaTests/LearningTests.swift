import AppKit
import Foundation
import Testing
import YappaCore

@testable import yappa

/// Words that any dictionary has, for tests that must not depend on the Mac's own.
private let ordinary: Set<String> = [
    "then", "than", "see", "you", "the", "report", "send", "it", "to", "graduation", "labs", "monday",
    "friday", "there", "their", "about", "release", "we", "should", "ship", "now",
]

@Test(arguments: [
    ("Priyanker", "Priyanka"), ("Aditya", "Aadhithya"), ("cube control", "kubectl"), ("yapper", "Yappa"),
    ("Zoe", "Zoë"),
])
func whatSoundsAlikeIsAlike(heard: String, meant: String) {
    #expect(WordLearning.likeness(heard, meant) >= 0.65)
}

@Test(arguments: [("Friday", "Priyanka"), ("the", "Aadhithya"), ("report", "kubectl"), ("", "Yappa")])
func unlikeWordsAreNot(one: String, other: String) {
    #expect(WordLearning.likeness(one, other) < 0.65)
}

@Test(arguments: [
    ("Priyanka", "send it to Priyanker, please", "Priyanker"),
    ("kubectl", "then run cube control again", "cube control"),
    ("Graduation Labs", "I work at graduation laps.", "graduation laps"),
])
func theMishearingIsFoundInTheLastDictation(name: String, text: String, heard: String) {
    #expect(WordLearning.heard(as: name, in: text) == heard)
}

@Test(arguments: [
    // Already there, nothing like it, and nothing at all.
    ("Priyanka", "send it to priyanka"), ("Priyanka", "see you on Friday"), ("Priyanka", ""),
])
func otherwiseNothingWasHeard(name: String, text: String) {
    #expect(WordLearning.heard(as: name, in: text) == nil)
}

@Test(arguments: [
    ("Priyanka", "Priyanka"), ("  Priyanka, ", "Priyanka"), ("Graduation Labs", "Graduation Labs"),
])
func aSelectionIsTidiedIntoAName(selection: String, name: String) {
    #expect(WordLearning.name(from: selection) == name)
}

@Test(arguments: [
    "", "   ", "...", "123", "let total = 0\n", "one two three four five", String(repeating: "a", count: 61),
])
func aLineOrASentenceIsNotAName(selection: String) {
    #expect(WordLearning.name(from: selection) == nil)
}

private func corrections(_ shown: String, _ edited: String) -> [WordLearning.Correction] {
    WordLearning.corrections(from: shown, to: edited) { ordinary.contains($0) }
}

@Test func aNamePutRightIsACorrection() {
    #expect(
        corrections("Send it to Priyanker, then ship.", "Send it to Priyanka, then ship.")
            == [.init(heard: "Priyanker", spelled: "Priyanka")])
    #expect(
        corrections("run cube control now", "run kubectl now")
            == [.init(heard: "cube control", spelled: "kubectl")])
    #expect(
        corrections("Priyanker and Aditya", "Priyanka and Aadhithya").map(\.spelled).sorted()
            == ["Aadhithya", "Priyanka"])
}

@Test(arguments: [
    // Grammar, capitals, punctuation, a rewrite, words only added or only taken out, and no change.
    ("better then that", "better than that"), ("at graduation labs", "at Graduation Labs"),
    ("see you", "see you."), ("see you Monday", "the report is about the release"),
    ("see you", "see you Friday"), ("see you now", "see you"), ("see you", "see you"),
])
func otherEditsAreNot(shown: String, edited: String) {
    #expect(corrections(shown, edited).isEmpty)
}

@MainActor @Test func theMacsDictionaryTellsNamesFromWords() {
    for word in ["than", "there", "report"] { #expect(spellsCorrectly(word), "\(word)") }
    for word in ["priyanka", "aadhithya", "kubectl"] { #expect(!spellsCorrectly(word), "\(word)") }
}

private func folder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
}

private let priyanka = WordLearning.Correction(heard: "Priyanker", spelled: "Priyanka")

@Test func theSecondTimeIsAskedAbout() throws {
    let log = CorrectionLog(file: folder().appending(path: "corrections.yaml"))
    #expect(try log.note([priyanka]) == nil)
    // Kept in the file, so that a restart does not forget.
    #expect(try CorrectionLog(file: log.file).note([priyanka]) == priyanka)
}

@Test func aNoIsNotAskedAgain() throws {
    let log = CorrectionLog(file: folder().appending(path: "corrections.yaml"))
    _ = try log.note([priyanka])
    _ = try log.note([priyanka])
    try log.answer(priyanka, add: false)
    #expect(try log.note([priyanka]) == nil)
    #expect(try log.note([priyanka]) == nil)
}

private func learner() -> Learner {
    let folder = folder()
    return Learner(
        dictionary: folder.appending(path: "words.yaml"),
        corrections: CorrectionLog(file: folder.appending(path: "corrections.yaml")),
        isOrdinary: { ordinary.contains($0) })
}

private func entries(_ learner: Learner) throws -> [NameDictionary.Entry] {
    try NameDictionary.load(from: learner.dictionary).entries
}

/// Dictates, and fixes the name in review.
@MainActor private func dictate(_ rig: Rig) async {
    rig.tap()
    rig.tap()
    await rig.done()
}

@MainActor private func fixing(_ learner: Learner, adds: Bool) throws -> Rig {
    try Rig(
        hears: "send it to Priyanker", reviews: true,
        answer: { $0.replacingOccurrences(of: "Priyanker", with: "Priyanka") }, learner: learner, adds: adds)
}

@MainActor @Test func theSecondFixAsksAndAYesIsUsedFromThenOn() async throws {
    let learner = learner()
    let rig = try fixing(learner, adds: true)
    await dictate(rig)
    #expect(rig.asked.isEmpty)
    await dictate(rig)
    #expect(rig.asked == ["Priyanka"])
    #expect(try entries(learner) == [.init("Priyanka", heard: "Priyanker")])
    #expect(rig.lastText == "send it to Priyanka")
    // Now it is right before the review opens.
    await dictate(rig)
    #expect(rig.shown.last == "send it to Priyanka")
    #expect(rig.asked.count == 1)
}

@MainActor @Test func afterANoNothingIsAddedOrAskedAgain() async throws {
    let learner = learner()
    let rig = try fixing(learner, adds: false)
    for _ in 1...4 { await dictate(rig) }
    #expect(rig.asked == ["Priyanka"])
    #expect(try entries(learner).isEmpty)
    #expect(rig.lastText == "send it to Priyanka")
}

@MainActor private func selected(_ text: String?) -> SelectionReader {
    SelectionReader(pasteboard: NSPasteboard(name: .init(UUID().uuidString)), selected: { text }, copy: {})
}

@MainActor @Test func theSelectedNameIsAddedWithWhatWasHeard() async throws {
    let learner = learner()
    let rig = try Rig(hears: "send it to Priyanker", learner: learner, selection: selected("Priyanka"))
    await dictate(rig)
    rig.addWordKey()
    await rig.finished()
    #expect(try entries(learner) == [.init("Priyanka", heard: "Priyanker")])
    #expect(rig.panel.message == .added("Priyanka", heard: "Priyanker"))
}

@MainActor @Test func withNothingDictatedTheSpellingIsAddedAlone() async throws {
    let learner = learner()
    let rig = try Rig(learner: learner, selection: selected("kubectl"))
    rig.addWordKey()
    await rig.finished()
    #expect(try entries(learner) == [.init("kubectl")])
    #expect(rig.panel.message == .added("kubectl", heard: nil))
}

@MainActor @Test(arguments: [nil, "a whole copied line\n"] as [String?])
func withoutANameSelectedNothingIsAdded(text: String?) async throws {
    let learner = learner()
    let rig = try Rig(learner: learner, selection: selected(text))
    rig.addWordKey()
    await rig.finished()
    #expect(try entries(learner).isEmpty)
    #expect(rig.panel.message == .selectWord)
}

@MainActor @Test func aPasswordFieldIsNotRead() async throws {
    let learner = learner()
    let rig = try Rig(learner: learner, selection: selected("hunter2"), field: .password)
    rig.addWordKey()
    await rig.finished()
    #expect(try entries(learner).isEmpty)
    #expect(rig.panel.message == .password)
}

@MainActor @Test func aDictionaryThatCannotBeReadIsNotWrittenOver() async throws {
    let learner = learner()
    try FileManager.default.createDirectory(
        at: learner.dictionary.deletingLastPathComponent(), withIntermediateDirectories: true)
    try "not: [a list".write(to: learner.dictionary, atomically: true, encoding: .utf8)
    let rig = try Rig(learner: learner, selection: selected("Priyanka"))
    rig.addWordKey()
    await rig.finished()
    #expect(try String(contentsOf: learner.dictionary, encoding: .utf8) == "not: [a list")
}

/// An app that does not say what is selected, but copies it.
@MainActor private func copying(_ word: String?, on pasteboard: NSPasteboard) -> SelectionReader {
    SelectionReader(
        pasteboard: pasteboard, selected: { nil },
        copy: {
            guard let word else { return }
            pasteboard.clearContents()
            pasteboard.setString(word, forType: .string)
        }, patience: .milliseconds(100))
}

@MainActor @Test(arguments: ["Priyanka", nil] as [String?])
func theClipboardIsAsItWasAfterReadingASelection(word: String?) async {
    let pasteboard = NSPasteboard(name: .init(UUID().uuidString))
    pasteboard.clearContents()
    pasteboard.setString("kept", forType: .string)
    #expect(await copying(word, on: pasteboard).read() == word)
    #expect(pasteboard.string(forType: .string) == "kept")
    pasteboard.releaseGlobally()
}

private func key(_ code: UInt16, in window: NSWindow) throws -> NSEvent {
    try #require(
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: window.windowNumber, context: nil, characters: "",
            charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
}

@MainActor @Test(arguments: [(36, true), (76, true), (53, false)] as [(UInt16, Bool)])
func returnSaysYesAndEscSaysNo(code: UInt16, yes: Bool) async throws {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom, reduceMotion: { true }, dock: { nil })
    let answer = Task { await panel.ask("Priyanka") }
    while !panel.isWaiting { await Task.yield() }
    #expect(panel.content.question == "Priyanka")
    // Another key is not an answer.
    panel.window.sendEvent(try key(0, in: panel.window))
    #expect(panel.isWaiting)
    panel.window.sendEvent(try key(code, in: panel.window))
    #expect(await answer.value == yes)
    #expect(!panel.isWaiting && !panel.window.isVisible)
}
