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

private func place(caret: CGRect?) -> PillLayout.Beside? {
    PillLayout.beside(caret: caret, screens: screens, width: PillLayout.floatingWidth)
}

@Test func theFloatingPillOpensBelowTheCursor() throws {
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

@Test func withoutACursorThereIsNowhereToFloat() {
    #expect(place(caret: nil) == nil, "the pill then goes to the bottom")
    #expect(place(caret: CGRect(x: -900, y: 600, width: 1, height: 18)) == nil)
}

@Test func theFloatingPositionIsReadFromTheConfig() throws {
    #expect(try Config(yaml: "pill:\n  position: floating").pill.position == .floating)
}
