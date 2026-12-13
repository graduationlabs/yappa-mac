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

/// A private clipboard holding a link, and a field that reads it when told to paste.
@MainActor
private final class Desk {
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

    func inserter(_ target: InsertionTarget) -> Inserter {
        var inserter = Inserter()
        inserter.pasteboard = pasteboard
        inserter.target = { target }
        inserter.paste = {
            self.pasted.append(self.pasteboard.string(forType: .string) ?? "")
            if let newer = self.meanwhile {
                self.pasteboard.clearContents()
                self.pasteboard.setString(newer, forType: .string)
            }
        }
        inserter.settle = .zero
        return inserter
    }

    var held: String? { pasteboard.string(forType: .string) }
}

@MainActor @Test func theClipboardIsPutBackAfterInserting() async {
    let desk = Desk()
    #expect(await desk.inserter(.textField).insert("see you Friday"))
    #expect(desk.pasted == ["see you Friday"])
    #expect(desk.held == "a link")
    #expect(desk.pasteboard.string(forType: .html) == "<a>a link</a>", "every kind of content")
}

@MainActor @Test func whenItCannotTellTheWordsStayOnTheClipboard() async {
    let desk = Desk()
    #expect(await desk.inserter(.unknown).insert("see you Friday") == false)
    #expect(desk.pasted == ["see you Friday"] && desk.held == "see you Friday")
    #expect(desk.pasteboard.data(forType: Inserter.transient) == nil)
}

@MainActor @Test(arguments: [InsertionTarget.noTextField, .password])
func withoutAFieldTheWordsAreOnlyCopied(target: InsertionTarget) async {
    let desk = Desk()
    #expect(await desk.inserter(target).insert("see you Friday") == false)
    #expect(desk.pasted.isEmpty && desk.held == "see you Friday")
}

@MainActor @Test func somethingCopiedMeanwhileIsKept() async {
    let desk = Desk()
    desk.meanwhile = "newer"
    _ = await desk.inserter(.textField).insert("see you Friday")
    #expect(desk.held == "newer")
}

@MainActor @Test func dictationIsRefusedInAPasswordField() throws {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { true }
    var inserter = Inserter()
    inserter.target = { .password }
    let dictation = try Dictation(config: Config(), pill: panel, inserter: inserter)

    let pressed = KeyInput(.modifiersChanged, code: 61, pressed: true)
    #expect(dictation.handle(pressed) == false)
    #expect(panel.message == .password)
    #expect(!dictation.isRecording)
    panel.close()
}
