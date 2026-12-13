import Foundation
import Testing
import YappaCore

@testable import yappa

/// A menu on a config file of its own, removed afterwards.
@MainActor
private func withMenu(_ body: (MenuModel, URL, () -> [Config]) throws -> Void) throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "yappa-\(UUID().uuidString).yaml")
    defer { try? FileManager.default.removeItem(at: file) }
    let menu = MenuModel(config: Config(), file: file)
    var applied: [Config] = []
    menu.onChange = { applied.append($0) }
    try body(menu, file) { applied }
}

@MainActor @Test func aSwitchInTheMenuIsSavedAndApplied() throws {
    try withMenu { menu, file, applied in
        menu.set(\.review, to: true)
        let saved = try Config.load(from: file)
        #expect(saved.review)
        #expect(applied().map(\.review) == [true])
        menu.set(\.review, to: true)
        #expect(applied().count == 1, "nothing changed")
    }
}

@MainActor @Test func aFileEditedByHandShowsInTheMenuAndIsKept() throws {
    try withMenu { menu, file, applied in
        try "pill:\n  position: bottom".write(to: file, atomically: true, encoding: .utf8)
        menu.reload()
        #expect(menu.config.pill.position == .bottom)
        menu.set(\.numbers, to: false)
        let saved = try Config.load(from: file)
        #expect(saved.pill.position == .bottom && !saved.numbers)
        #expect(applied().count == 2)
    }
}

@MainActor @Test func aBrokenFileIsNotOverwritten() throws {
    try withMenu { menu, file, _ in
        try "review: maybe".write(to: file, atomically: true, encoding: .utf8)
        menu.set(\.numbers, to: false)
        #expect(menu.broken)
        let kept = try String(contentsOf: file, encoding: .utf8)
        #expect(kept == "review: maybe")
    }
}

@MainActor @Test func aShortcutIsWrittenAsMacOSWritesIt() {
    #expect(MenuContent.symbols(for: "control+command+v") == "⌃⌘V")
    #expect(MenuContent.symbols(for: "command+shift+space") == "⇧⌘Space")
}

@MainActor @Test func aShortcutThatWouldNotLoadIsNotSaved() throws {
    try withMenu { menu, file, applied in
        menu.set(\.shortcut.key, to: "a")
        #expect(menu.problem != nil)
        #expect(menu.config.shortcut.key == "right_option")
        #expect(applied().isEmpty)
        menu.set(\.shortcut.key, to: "control+space")
        #expect(menu.problem == nil)
    }
}

@MainActor @Test func pressedKeysBecomeTheShortcut() throws {
    try withMenu { menu, file, _ in
        #expect(menu.record(KeyInput(.down, code: 49)) == nil, "not recording")
        menu.startRecording(\.shortcut.key)
        #expect(menu.record(KeyInput(.down, code: 49, modifiers: [.control])) == true)
        #expect(menu.recording == nil)
        let saved = try Config.load(from: file)
        #expect(saved.shortcut.key == "control+space")
    }
}

@Test func theCreditCarriesTheCurrentYear() {
    let year = Calendar(identifier: .gregorian).component(.year, from: .now)
    #expect(Signature.credit() == "A Graduation Labs production, \(year).")
}

@Test func thePillPreviewOpensListensAndCloses() {
    #expect(PillPreview.progress(at: 0) == 0)
    #expect(PillPreview.progress(at: 1) == 1)
    #expect(PillPreview.progress(at: PillPreview.loop - 0.1) == 0)
    #expect(PillPreview.progress(at: PillPreview.loop + 1) == 1, "and again")
}
