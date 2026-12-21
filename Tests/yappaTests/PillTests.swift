import AppKit
import Testing
import YappaCore

@testable import yappa

/// Every character one point wide.
private func lines(_ text: String, width: Double) -> [String] {
    PillContent.lines(of: text, width: width) { Double($0.count) }
}

@Test func thePillListensUntilWordsArrive() {
    var pill = PillContent()
    pill.open()
    #expect(pill.isOpen && pill.text == "Listening")
    pill.hear("send the report")
    #expect(pill.text == "send the report")
    pill.close()
    #expect(!pill.isOpen)
}

@Test func wordsForADictationThatIsOverAreDropped() {
    var pill = PillContent()
    pill.hear("too early")
    #expect(pill.words.isEmpty)
    pill.open()
    pill.hear("first")
    pill.close()
    pill.hear("too late")
    #expect(pill.words == "first")
    pill.open()
    #expect(pill.text == "Listening")
}

@Test func wordsWrapToTheWidth() {
    #expect(lines("one two three four", width: 9) == ["one two", "three", "four"])
    #expect(lines("a enormously b", width: 5) == ["a", "enormously", "b"])
    #expect(lines("", width: 5).isEmpty)
}

@Test func thePillGrowsToFourLines() {
    #expect(PillLayout.height(lines: 0) == 44)
    #expect(PillLayout.height(lines: 1) == 44)
    #expect(PillLayout.height(lines: 3) == 86)
    #expect(PillLayout.height(lines: 9) == PillLayout.height(lines: 4))
}

/// A second display to the left of the main one, with a menu bar and a Dock.
private let screen = CGRect(x: -1512, y: 0, width: 1512, height: 982)
private let visible = CGRect(x: -1512, y: 70, width: 1512, height: 874)

@Test func theTopPillHangsFromTheTopEdgeAroundTheNotch() {
    let window = PillLayout.window(.top, screen: screen, visible: visible, notch: 38)
    #expect(window.maxY == screen.maxY)
    #expect(window.midX == screen.midX)
    #expect(window.height == PillLayout.height(lines: 4) + 38)
    let without = PillLayout.window(.top, screen: screen, visible: visible, notch: 0)
    #expect(without.maxY == screen.maxY && without.height == PillLayout.height(lines: 4))
}

@Test func theBottomPillSitsAboveTheDock() {
    let window = PillLayout.window(.bottom, screen: screen, visible: visible, notch: 38)
    #expect(window.minY == visible.minY + PillLayout.margin)
    #expect(window.midX == screen.midX)
    #expect(window.height == PillLayout.height(lines: 4), "the notch is not its concern")
}

private let notch = CGSize(width: 185, height: 32)

@Test func theTopPillGrowsOutOfTheNotch() {
    let shut = PillMotion.frame(.top, at: 0, body: 44, notch: notch)
    #expect(shut == .init(width: 185, height: 32, wordsOpacity: 0), "no bigger than the notch itself")
    let open = PillMotion.frame(.top, at: 1, body: 44, notch: notch)
    #expect(open == .init(width: PillLayout.width, height: 76, wordsOpacity: 1))
    #expect(PillMotion.frame(.top, at: 0, body: 44, notch: .zero).height == 0, "from the edge")
}

@Test func theBottomPillOpensFromALine() {
    let shut = PillMotion.frame(.bottom, at: 0, body: 44, notch: .zero)
    #expect(shut == .init(width: 120, height: 3, wordsOpacity: 0))
    let open = PillMotion.frame(.bottom, at: 1, body: 44, notch: .zero)
    #expect(open == .init(width: PillLayout.width, height: 44, wordsOpacity: 1))
}

@Test(arguments: [Config.Pill.Position.top, .bottom])
func theWordsWaitForRoomAndThePillStaysInItsWindow(position: Config.Pill.Position) {
    for notch in [notch, .zero] {
        let window = PillLayout.window(position, screen: screen, visible: visible, notch: notch.height)
        for step in 0...100 {
            let frame = PillMotion.frame(
                position, at: Double(step) / 100, body: PillLayout.height(lines: 4), notch: notch)
            #expect(frame.width + 2 * PillLayout.flare <= window.width)
            #expect(frame.height <= window.height)
            if step <= 50 { #expect(frame.wordsOpacity == 0) }
        }
    }
}

@MainActor @Test func withReduceMotionThePillGoesAtOnce() {
    _ = NSApplication.shared
    let still = PillPanel(position: .bottom) { true }
    still.open()
    #expect(still.window.isVisible)
    still.close()
    #expect(!still.window.isVisible)

    let moving = PillPanel(position: .bottom) { false }
    moving.open()
    moving.close()
    #expect(moving.window.isVisible, "it is still closing")
    moving.window.orderOut(nil)
}

@Test func aMessageReplacesTheWords() {
    var pill = PillContent()
    pill.say(.inserted)
    #expect(pill.message == nil, "there is no pill to say it in")
    pill.open()
    pill.hear("see you")
    pill.say(.copied)
    pill.hear("too late")
    #expect(pill.message == .copied && pill.words == "see you")
    pill.open()
    #expect(pill.message == nil)
}

@Test func theShortMessagesShrinkThePill() {
    #expect(PillContent.Message.inserted.width < PillContent.Message.copied.width)
    #expect(PillContent.Message.copied.width < Double(PillLayout.width))
    #expect(PillContent.Message.password.width == Double(PillLayout.width))
}

@Test func aShortMessageNeverMakesThePillNarrowerThanTheNotch() {
    let tick: CGFloat = 120
    let top = PillMotion.frame(.top, at: 1, body: 44, notch: notch, width: tick)
    #expect(top.width == notch.width)
    #expect(PillMotion.frame(.bottom, at: 1, body: 44, notch: .zero, width: tick).width == tick)
}

@Test(arguments: [PillContent.Message.inserted, .copied, .password, .cleaning, .cleanupFailed])
func besideTheNotchAMessageIsNoTallerThanTheNotch(message: PillContent.Message) {
    let size = PillLayout.size(of: message, notch: notch, side: 60)
    let open = PillMotion.frame(.top, at: 1, body: size.height, notch: notch, width: size.width)
    #expect(open.height == notch.height)
    #expect(open.width == notch.width + 2 * (60 + PillLayout.notchGap + PillLayout.notchEnd))
    #expect(open.width < PillLayout.width)
}

@Test(arguments: [PillContent.Message.inserted, .copied, .password, .cleaning, .cleanupFailed])
func withoutANotchAMessageKeepsItsLineAndWords(message: PillContent.Message) {
    let size = PillLayout.size(of: message, notch: .zero, side: 60)
    #expect(size == CGSize(width: message.width, height: PillLayout.height(lines: 1)))
}

@MainActor @Test func theRehearsalLeavesNothingBehind() async {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { false }
    await panel.rehearse()
    #expect(!panel.window.isVisible)
    #expect(panel.window.alphaValue == 1)
    #expect(panel.message == nil)
}

@MainActor @Test func aDictationDuringTheRehearsalIsSeen() async throws {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { false }
    let rehearsal = Task { await panel.rehearse() }
    try await Task.sleep(for: .milliseconds(100))
    panel.open()
    await rehearsal.value
    #expect(panel.window.isVisible)
    #expect(panel.window.alphaValue == 1)
    panel.window.orderOut(nil)
}

/// A 1920 by 1080 screen to the right of a first display 982 high, as the Accessibility interface and AppKit
/// each see it.
private let beside = CGRect(x: 1512, y: 0, width: 1920, height: 1080)

@Test func thePillStaysAboveADockThatShows() {
    let dock = CGRect(x: 2097, y: 897, width: 750, height: 75)
    let visible = PillLayout.above(dock: dock, visible: beside, screen: beside, top: 982)
    #expect(visible == CGRect(x: 1512, y: 85, width: 1920, height: 995))
}

@Test func aHiddenDockOrOneElsewhereLeavesThePillAtTheBottom() {
    let hidden = CGRect(x: 2097, y: 982, width: 750, height: 75)
    let onTheOther = CGRect(x: 351, y: 897, width: 810, height: 75)
    let atTheSide = CGRect(x: 1512, y: 200, width: 75, height: 600)
    // As seen on a real screen: room kept for a Dock that had moved to the other one.
    let stale = CGRect(x: 1512, y: 81, width: 1920, height: 999)
    for dock in [hidden, onTheOther, atTheSide] {
        #expect(PillLayout.above(dock: dock, visible: stale, screen: beside, top: 982) == beside)
    }
    // Without the Accessibility permission there is only what macOS says.
    #expect(PillLayout.above(dock: nil, visible: stale, screen: beside, top: 982) == stale)
}

@MainActor private final class FakeDock {
    var rect: CGRect?
}

/// Waits for the panel to get there, however busy the other tests keep the main actor.
@MainActor private func settle(_ panel: PillPanel, at y: CGFloat) async throws {
    for _ in 0..<250 where panel.window.frame.minY != y { try await Task.sleep(for: .milliseconds(20)) }
    #expect(panel.window.frame.minY == y)
}

@MainActor @Test func theBottomPillMovesWithTheDock() async throws {
    _ = NSApplication.shared
    let screen = try #require(NSScreen.main)
    let top = try #require(NSScreen.screens.first).frame.maxY
    let dock = FakeDock()
    let hidden = CGRect(x: screen.frame.midX - 300, y: top - screen.frame.minY, width: 600, height: 150)
    dock.rect = hidden
    let panel = PillPanel(
        position: .bottom, reduceMotion: { true }, activeWindow: { screen.frame }, pointer: { nil },
        dock: { dock.rect })
    panel.open()
    let low = panel.window.frame.minY
    // A Dock whose top is well above anything the screen reserves already.
    dock.rect = CGRect(
        x: screen.frame.midX - 300, y: top - screen.frame.minY - 150, width: 600, height: 150)
    try await settle(panel, at: screen.frame.minY + 150 + PillLayout.margin)
    dock.rect = hidden
    try await settle(panel, at: low)
    panel.close()
}

@MainActor @Test func everyOpeningHasAWindowOfItsOwnAtItsFinalSize() {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { true }
    panel.open()
    let first = panel.window
    let frame = first.frame
    // Saying something on an open pill keeps its window.
    panel.say(.inserted)
    #expect(panel.window === first)
    panel.close()
    panel.open()
    #expect(panel.window !== first)
    #expect(!first.isVisible && panel.window.isVisible)
    // Not an empty window that is then moved: the pill would fly in from its corner.
    #expect(panel.window.frame == frame && panel.window.contentView?.frame.size == frame.size)
    panel.close()
}

@MainActor @Test func oldWindowsDoNotPileUp() async throws {
    _ = NSApplication.shared
    let panel = PillPanel(position: .bottom) { true }
    var old: [() -> NSWindow?] = []
    for _ in 1...5 {
        panel.open()
        weak let window = panel.window
        old.append { window }
        panel.close()
    }
    // macOS lets go of a window on a later turn of the main loop.
    for _ in 0..<100 where old.dropLast().contains(where: { $0() != nil }) {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(old.dropLast().allSatisfy { $0() == nil })
}

@Test func theScreenWithMostOfTheActiveWindowOrPointerIsChosen() {
    let main = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let external = CGRect(x: 1512, y: 0, width: 2560, height: 1440)
    let screens = [main, external]

    // Mostly on the external display.
    let mostlyExternal = CGRect(x: 1400, y: 100, width: 1000, height: 800)
    #expect(PillLayout.screen(with: mostlyExternal, pointer: CGPoint(x: 100, y: 100), among: screens) == 1)

    // A desktop/spanning window covering multiple screens uses the pointer's screen.
    let spanning = CGRect(x: 0, y: 0, width: 4072, height: 1440)
    #expect(PillLayout.screen(with: spanning, pointer: CGPoint(x: 692, y: 545), among: screens) == 0)
    #expect(PillLayout.screen(with: spanning, pointer: CGPoint(x: 2000, y: 500), among: screens) == 1)

    // No window reported: falls back to the pointer's screen.
    #expect(PillLayout.screen(with: nil, pointer: CGPoint(x: 2000, y: 500), among: screens) == 1)
    #expect(PillLayout.screen(with: nil, pointer: CGPoint(x: 200, y: 200), among: screens) == 0)

    // Off-screen window: falls back to the pointer's screen.
    let offscreen = CGRect(x: 9000, y: 9000, width: 400, height: 400)
    #expect(PillLayout.screen(with: offscreen, pointer: CGPoint(x: 2000, y: 500), among: screens) == 1)

    // Neither matches any screen.
    #expect(PillLayout.screen(with: nil, pointer: CGPoint(x: -500, y: -500), among: screens) == nil)
}

@Test func pillPreviewUsesHighContrastPewterBackground() {
    #expect(PillPreview.screenBackgroundHex == 0x52565E)
}

@MainActor @Test func pillPanelUsesInjectedGlassOpacity() {
    let panel = PillPanel(position: .bottom, glassOpacity: 0.42) { true }
    #expect(panel.glassOpacity == 0.42)
    panel.move(to: .top, palette: .pastelBlue, shortcut: Config().shortcut, glassOpacity: 0.75)
    #expect(panel.glassOpacity == 0.75)
}
