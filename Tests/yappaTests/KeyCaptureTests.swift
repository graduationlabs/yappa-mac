import Testing
import YappaCore

@Test func aModifierAloneCountsWhenItIsLetGo() {
    var capture = KeyCapture()
    #expect(capture.handle(KeyInput(.modifiersChanged, code: 61, pressed: true)).outcome == .waiting)
    let released = capture.handle(KeyInput(.modifiersChanged, code: 61, pressed: false))
    #expect(released.outcome == .captured(KeyCombo(code: 61)))
}

@Test func aKeyWithItsModifiersIsCapturedAndEscapeCancels() {
    var capture = KeyCapture()
    _ = capture.handle(KeyInput(.modifiersChanged, code: 59, pressed: true))
    let pressed = capture.handle(KeyInput(.down, code: 49, modifiers: [.control]))
    #expect(pressed.outcome == .captured(KeyCombo(modifiers: [.control], code: 49)))
    #expect(pressed.swallow)
    #expect(capture.handle(KeyInput(.down, code: 53)).outcome == .cancelled)
    #expect(!capture.handle(KeyInput(.up, code: 53)).swallow)
}
