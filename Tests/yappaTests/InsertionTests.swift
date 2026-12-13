import AppKit
import Testing
import YappaCore

@testable import yappa

private let readings: [(String?, String?, Bool, Bool, InsertionTarget)] = [
    ("AXTextField", nil, true, false, InsertionTarget.textField),
    ("AXTextArea", nil, true, false, .textField),
    ("AXTextArea", nil, false, false, .unknown),
    ("AXTextField", "AXSecureTextField", true, false, .password),
    ("AXTextArea", nil, true, true, .textField),
    (nil, nil, false, true, .password),
    ("AXButton", nil, false, false, .noTextField),
    ("AXWebArea", nil, false, false, .unknown),
    (nil, nil, false, false, .unknown),
]

@Test(arguments: readings)
func theTargetIsReadCautiously(
    role: String?, subrole: String?, editable: Bool, secure: Bool, expected: InsertionTarget
) {
    let target = InsertionTarget(role: role, subrole: subrole, editable: editable, secureInput: secure)
    #expect(target == expected)
}

/// A private clipboard holding a link, and an app that may or may not read it when told to paste.
@MainActor
final class Desk {
    let pasteboard = NSPasteboard.withUniqueName()
    var pasted: [String] = []
    var meanwhile: String?

    init() {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("a link", forType: .string)
        item.setString("<a>a link</a>", forType: .html)
        pasteboard.writeObjects([item])
    }

    func inserter(into target: InsertionTarget, reads: Bool = true) -> Inserter {
        var inserter = Inserter()
        inserter.pasteboard = pasteboard
        inserter.target = { target }
        inserter.paste = {
            if reads { self.pasted.append(self.pasteboard.string(forType: .string) ?? "") }
            if let newer = self.meanwhile {
                self.pasteboard.clearContents()
                self.pasteboard.setString(newer, forType: .string)
            }
        }
        inserter.patience = .zero
        inserter.settle = .zero
        return inserter
    }

    /// Returns whether Yappa reported the words as taken.
    func insert(into target: InsertionTarget, reads: Bool = true) async -> Bool? {
        var taken: Bool?
        await inserter(into: target, reads: reads).insert("see you Friday") { taken = $0 }
        return taken
    }

    var held: String? { pasteboard.string(forType: .string) }
}

@Test(arguments: ["AXList", "AXScrollArea", "AXGroup", nil])
func inFinderNothingIsPastedWithoutATextBox(role: String?) {
    let target = InsertionTarget(
        role: role, subrole: nil, editable: false, secureInput: false, app: "com.apple.finder")
    #expect(target == .noTextField)
}

@Test func finderTextBoxesStillTakeWords() {
    let renaming = InsertionTarget(
        role: "AXTextField", subrole: nil, editable: true, secureInput: false, app: "com.apple.finder")
    #expect(renaming == .textField)
}

@MainActor @Test(arguments: [InsertionTarget.textField, .unknown])
func whenTheWordsAreReadTheClipboardIsPutBack(target: InsertionTarget) async {
    let desk = Desk()
    #expect(await desk.insert(into: target) == true)
    #expect(desk.pasted == ["see you Friday"])
    #expect(desk.held == "a link")
    #expect(desk.pasteboard.string(forType: .html) == "<a>a link</a>", "every kind of content")
}

@MainActor @Test(arguments: [InsertionTarget.textField, .unknown])
func whenNothingReadsTheWordsTheyStay(target: InsertionTarget) async {
    let desk = Desk()
    #expect(await desk.insert(into: target, reads: false) == false)
    #expect(desk.held == "see you Friday")
    #expect(desk.pasteboard.data(forType: Inserter.transient) == nil, "an ordinary copy")
}

@MainActor @Test(arguments: [InsertionTarget.noTextField, .password])
func withoutAFieldTheWordsAreOnlyCopied(target: InsertionTarget) async {
    let desk = Desk()
    #expect(await desk.insert(into: target) == false)
    #expect(desk.pasted.isEmpty && desk.held == "see you Friday")
}

@MainActor @Test func somethingCopiedMeanwhileIsKept() async {
    let desk = Desk()
    desk.meanwhile = "newer"
    _ = await desk.insert(into: .textField)
    #expect(desk.held == "newer")
}

@Test func aReadBeforeThePasteDoesNotCount() {
    for (early, expected) in [(true, Offer.Read.early), (false, .afterPaste)] {
        let offer = Offer("words")
        let item = NSPasteboardItem()
        if !early { offer.pasteStarts() }
        offer.pasteboard(nil, item: item, provideDataForType: .string)
        #expect(offer.read == expected)
        #expect(item.string(forType: .string) == "words")
    }
}

@MainActor @Test func dictationIsRefusedInAPasswordField() throws {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { true }
    var inserter = Inserter()
    inserter.target = { .password }
    var played: [Sound] = []
    let dictation = try Dictation(config: Config(), pill: panel, inserter: inserter) { played.append($0) }

    let pressed = KeyInput(.modifiersChanged, code: 61, pressed: true)
    #expect(dictation.handle(pressed) == false)
    #expect(panel.message == .password)
    #expect(!dictation.isRecording)
    #expect(played == [.refused])
    panel.close()
}

/// Presses the paste-last shortcut, with `words` as the last dictation, and waits for what it does.
@MainActor
private func pasteLast(
    _ words: String?, into target: InsertionTarget
) async throws -> (Desk, PillPanel, [Sound]) {
    _ = NSApplication.shared
    let desk = Desk()
    let panel = PillPanel(position: .bottom) { true }
    var played: [Sound] = []
    let dictation = try Dictation(config: Config(), pill: panel, inserter: desk.inserter(into: target)) {
        played.append($0)
    }
    dictation.lastText = words
    let pressed = KeyInput(.down, code: 9, modifiers: [.control, .command])
    #expect(dictation.handle(pressed), "the app in front does not see the shortcut")
    await dictation.work?.value
    return (desk, panel, played)
}

@MainActor @Test func theLastDictationCanBePastedAgain() async throws {
    let (desk, panel, played) = try await pasteLast("see you Friday", into: .textField)
    #expect(played == [.finish])
    #expect(desk.pasted == ["see you Friday"])
    #expect(desk.held == "a link")
    #expect(panel.message == .inserted)
    panel.close()
}

@MainActor @Test func beforeAnyDictationThereIsNothingToPaste() async throws {
    let (desk, panel, played) = try await pasteLast(nil, into: .textField)
    #expect(played.isEmpty)
    #expect(desk.pasted.isEmpty && desk.held == "a link")
    #expect(panel.message == nil)
}

@MainActor @Test func theLastDictationIsNotPastedIntoAPasswordField() async throws {
    let (desk, panel, played) = try await pasteLast("see you Friday", into: .password)
    #expect(played == [.refused])
    #expect(desk.pasted.isEmpty && desk.held == "a link")
    #expect(panel.message == .password)
    panel.close()
}
