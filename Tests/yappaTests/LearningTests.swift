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

private func learned(_ selection: String, after text: String) -> [WordLearning.Learned] {
    WordLearning.learned(from: selection, after: text) { ordinary.contains($0) }
}

@Test func aCorrectedSentenceGivesEveryName() {
    #expect(
        learned(
            "Send Priyanka's report to Aadhithya, then ship kubectl.",
            after: "Send Priyanker's report to Aditya, then ship cube control.")
            == [
                .init("Priyanka", heard: "Priyanker"), .init("Aadhithya", heard: "Aditya"),
                .init("kubectl", heard: "cube control"),
            ])
}

@Test func onlyPartOfTheDictationNeedsToBeSelected() {
    #expect(
        learned("to Priyanka and Aadhithya", after: "we should send it to Priyanker and Aditya on Monday")
            .map(\.spelled) == ["Priyanka", "Aadhithya"])
}

@Test func wordsThatAreNewOrOrdinaryOrRightAlreadyAreNotLearned() {
    // Zyxel was never dictated, "there" is in any dictionary, and Priyanka was heard right.
    #expect(
        learned(
            "we should ship it there to Priyanka and Zyxel now",
            after: "we should ship it their to Priyanka now please"
        ).isEmpty)
}

@Test func oneNameStillWorksAsBefore() {
    #expect(learned("Priyanka", after: "send it to Priyanker") == [.init("Priyanka", heard: "Priyanker")])
    #expect(learned("Graduation Labs", after: "") == [.init("Graduation Labs")])
    #expect(learned("let total = 0\n", after: "let total").isEmpty)
    #expect(learned("", after: "send it").isEmpty)
}

@MainActor @Test func theMacsDictionaryTellsNamesFromWords() {
    for word in ["than", "there", "report"] { #expect(spellsCorrectly(word), "\(word)") }
    for word in ["priyanka", "aadhithya", "kubectl"] { #expect(!spellsCorrectly(word), "\(word)") }
}

private func folder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
}

private func learner() -> Learner {
    let folder = folder()
    return Learner(
        dictionary: folder.appending(path: "words.yaml"),
        isOrdinary: { ordinary.contains($0) })
}

private func entries(_ learner: Learner) throws -> [NameDictionary.Entry] {
    try NameDictionary.load(from: learner.dictionary).entries
}

@MainActor private func dictate(_ rig: Rig) async {
    rig.tap()
    rig.tap()
    await rig.done()
}

@MainActor @Test func aKnownNameIsPutRightBeforeTheReview() async throws {
    let learner = learner()
    try NameDictionary([.init("Priyanka", heard: "Priyanker")]).save(to: learner.dictionary)
    let rig = try Rig(hears: "send it to Priyanker", reviews: true, learner: learner)
    await dictate(rig)
    #expect(rig.shown == ["send it to Priyanka"])
}

@MainActor private func selected(_ text: String?) -> SelectionReader {
    SelectionReader(pasteboard: NSPasteboard(name: .init(UUID().uuidString)), selected: { text }, copy: {})
}

@MainActor @Test func aSelectedSentenceAddsEveryName() async throws {
    let learner = learner()
    let rig = try Rig(
        hears: "send it to Priyanker and Aditya", learner: learner,
        selection: selected("send it to Priyanka and Aadhithya"))
    await dictate(rig)
    rig.addWordKey()
    await rig.finished()
    #expect(
        try entries(learner) == [
            .init("Priyanka", heard: "Priyanker"), .init("Aadhithya", heard: "Aditya"),
        ])
    #expect(rig.panel.message == .addedSeveral(["Priyanka", "Aadhithya"]))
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
