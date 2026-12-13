import CoreGraphics
import Testing
import YappaCore

private let screens = [
    (
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        visible: CGRect(x: 0, y: 70, width: 1512, height: 874)
    )
]
private let room = PillLayout.flare + PillLayout.slack

private func place(caret: CGRect?, mouse: CGPoint? = nil) -> PillLayout.Beside? {
    PillLayout.beside(caret: caret, mouse: mouse, screens: screens, width: PillLayout.narrowWidth)
}

@Test func theCursorPillOpensBelowTheCursor() throws {
    let beside = try #require(place(caret: CGRect(x: 400, y: 600, width: 1, height: 18)))
    #expect(beside.below)
    #expect(beside.window.maxY == 600 - PillLayout.cursorGap)
    #expect(beside.window.minX == 400 - PillLayout.padding.side - room)
}

@Test func itGoesAboveWhenThereIsNoRoomBelow() throws {
    let beside = try #require(place(caret: CGRect(x: 400, y: 100, width: 1, height: 18)))
    #expect(!beside.below)
    #expect(beside.window.minY == 118 + PillLayout.cursorGap)
}

@Test(arguments: [(2.0, 0.0), (1500.0, 1512.0 - 340.0)])
func thePillStaysOnTheScreen(x: Double, left: Double) throws {
    let beside = try #require(place(caret: CGRect(x: x, y: 600, width: 1, height: 18)))
    let edge: CGFloat = beside.window.minX + room
    #expect(edge == CGFloat(left))
}

@Test func theMouseStandsInForACursorTheAppDoesNotReport() throws {
    let beside = try #require(place(caret: nil, mouse: CGPoint(x: 700, y: 500)))
    #expect(beside.window.minX == 700 - PillLayout.padding.side - room)
    // A cursor reported off every screen is no better than none.
    #expect(
        place(caret: CGRect(x: -900, y: 600, width: 1, height: 18), mouse: CGPoint(x: 700, y: 500)) == beside)
    #expect(place(caret: nil) == nil, "with neither, the pill goes to the bottom")
}

@Test func theCursorPositionIsReadFromTheConfig() throws {
    let config = try Config(yaml: "pill:\n  position: cursor\n  cursor_width: full")
    #expect(config.pill.position == .cursor && config.pill.cursorWidth == .full)
    #expect(Config().pill.cursorWidth == .narrow)
}
