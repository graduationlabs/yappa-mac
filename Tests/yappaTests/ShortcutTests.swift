import Testing
import YappaCore

private func run(_ mode: Config.Shortcut.Mode, _ events: [(Recording.Event, Double)]) -> [Recording.Action?] {
    var recording = Recording(mode: mode)
    return events.map { recording.handle($0.0, at: $0.1) }
}

@Test func holdRecordsWhileDown() {
    #expect(run(.hold, [(.shortcutDown, 0), (.shortcutUp, 2)]) == [.start, .finish])
}

@Test func holdIgnoresAVeryShortPress() {
    #expect(run(.hold, [(.shortcutDown, 0), (.shortcutUp, 0.1)]) == [.start, .cancel])
}

@Test func tapStartsAndStopsOnPresses() {
    let events: [(Recording.Event, Double)] = [
        (.shortcutDown, 0), (.shortcutUp, 3), (.shortcutDown, 5), (.shortcutUp, 5.1),
    ]
    #expect(run(.tap, events) == [.start, nil, .finish, nil])
}

@Test func autoIsBothHoldAndTap() {
    #expect(run(.auto, [(.shortcutDown, 0), (.shortcutUp, 2)]) == [.start, .finish])
    let tapped: [(Recording.Event, Double)] = [(.shortcutDown, 0), (.shortcutUp, 0.1), (.shortcutDown, 5)]
    #expect(run(.auto, tapped) == [.start, nil, .finish])
}

@Test(arguments: [Config.Shortcut.Mode.hold, .tap, .auto])
func keysWhileRecording(mode: Config.Shortcut.Mode) {
    let events: [(Recording.Event, Double)] = [
        (.escape, 0), (.shortcutDown, 1), (.cleanupKey, 3), (.reviewKey, 4), (.escape, 5), (.cleanupKey, 6),
    ]
    #expect(run(mode, events) == [nil, .start, .toggleCleanup, .toggleReview, .cancel, nil])
}

@Test func anotherKeyRightAfterTheShortcutMeansTyping() {
    #expect(run(.auto, [(.shortcutDown, 0), (.otherKey, 0.2)]) == [.start, .cancel])
    #expect(run(.auto, [(.shortcutDown, 0), (.otherKey, 3)]) == [.start, nil])
}

private func router(_ key: String) throws -> KeyRouter {
    var config = Config()
    config.shortcut.key = key
    return try KeyRouter(config: config)
}

@Test func aModifierShortcutIsNotHidden() throws {
    var keys = try router("right_option")
    let down = keys.handle(KeyInput(.modifiersChanged, code: 61, pressed: true), at: 0)
    #expect(down == .init(action: .start))
    #expect(keys.handle(KeyInput(.down, code: 8), at: 0.5) == .init(action: .toggleCleanup, swallow: true))
    #expect(keys.handle(KeyInput(.down, code: 8, isRepeat: true), at: 0.6) == .init(swallow: true))
    #expect(keys.handle(KeyInput(.up, code: 8), at: 0.7) == .init(swallow: true))
    #expect(keys.handle(KeyInput(.modifiersChanged, code: 61), at: 2) == .init(action: .finish))
    // The left key is a different key, and C is typed as usual when not recording.
    #expect(keys.handle(KeyInput(.modifiersChanged, code: 58, pressed: true), at: 3) == .init())
    #expect(keys.handle(KeyInput(.down, code: 8), at: 4) == .init())
}

@Test func aCombinationIsHiddenAndNeedsItsModifiers() throws {
    var keys = try router("control+space")
    #expect(keys.handle(KeyInput(.down, code: 49), at: 0) == .init())
    let down = keys.handle(KeyInput(.down, code: 49, modifiers: [.control]), at: 1)
    #expect(down == .init(action: .start, swallow: true))
    #expect(keys.handle(KeyInput(.down, code: 0), at: 1.2) == .init(), "typing carries on")
    #expect(keys.handle(KeyInput(.up, code: 49), at: 3) == .init(action: .finish, swallow: true))
}

@Test func onlyTheNewShortcutWorks() throws {
    var keys = try router("f13")
    #expect(keys.handle(KeyInput(.modifiersChanged, code: 61, pressed: true), at: 0) == .init())
    #expect(keys.handle(KeyInput(.down, code: 105), at: 1).action == .start)
}

@Test func shortcutsAreReadAndWritten() throws {
    for text in ["right_option", "f13", "control+space", "shift+command+d"] {
        #expect(try KeyCombo(text).text == text)
    }
    #expect(try KeyCombo("Command + Shift + D").text == "shift+command+d")
}

@Test(arguments: ["a", "space", "hyper+a", "control+nothing", "control+right_option", "", "control+"])
func unusableShortcutsAreRefused(text: String) {
    #expect(throws: ConfigError.self) { try KeyCombo(text) }
}

@Test func clashesWithSystemShortcutsAreFound() throws {
    let system = [try KeyCombo("command+space"), try KeyCombo("control+up")]
    let chosen = try KeyCombo("command+space")
    #expect(system.contains(chosen))
    #expect(chosen.familiarUse == "Spotlight")
    #expect(!system.contains(try KeyCombo("control+space")))
    #expect(try KeyCombo("right_option").familiarUse == nil)
}

@Test func pasteLastHasItsOwnShortcut() throws {
    var keys = try router("right_option")
    let pressed = keys.handle(KeyInput(.down, code: 9, modifiers: [.control, .command]), at: 0)
    #expect(pressed == .init(swallow: true, pasteLast: true))
    let held = KeyInput(.down, code: 9, modifiers: [.control, .command], isRepeat: true)
    #expect(keys.handle(held, at: 0.1) == .init(swallow: true), "once for each press")
    #expect(keys.handle(KeyInput(.up, code: 9), at: 0.2) == .init(swallow: true))
    #expect(keys.handle(KeyInput(.down, code: 9, modifiers: [.command]), at: 1) == .init(), "plain paste")
}

@Test func nothingIsPastedAgainWhileRecording() throws {
    var keys = try router("right_option")
    _ = keys.handle(KeyInput(.modifiersChanged, code: 61, pressed: true), at: 0)
    let pressed = keys.handle(KeyInput(.down, code: 9, modifiers: [.control, .command]), at: 3)
    #expect(!pressed.pasteLast)
}

@Test(arguments: ["right_command", "right_option"])
func pasteLastCannotBeAModifierOnItsOwn(key: String) {
    #expect(throws: ConfigError.self) { try Config(yaml: "shortcut:\n  paste_last_key: \(key)") }
}

@Test func theTwoShortcutsMustDiffer() {
    #expect(throws: ConfigError.self) { try Config(yaml: "shortcut:\n  key: control+command+v") }
}

private func twiceRouter(_ mode: Config.Shortcut.Mode = .auto) throws -> KeyRouter {
    var config = Config()
    config.shortcut.key = "left_control"
    config.shortcut.pressTwice = true
    config.shortcut.mode = mode
    return try KeyRouter(config: config)
}

private func control(_ pressed: Bool) -> KeyInput {
    KeyInput(.modifiersChanged, code: 59, pressed: pressed, modifiers: pressed ? [.control] : [])
}

/// Presses and releases at the given times, and returns what each did.
private func press(_ keys: inout KeyRouter, _ times: [Double]) -> [Recording.Action] {
    times.enumerated().compactMap { keys.handle(control($0.offset % 2 == 0), at: $0.element).action }
}

@Test func twoQuickPressesStartAndOnePressStops() throws {
    var keys = try twiceRouter()
    #expect(press(&keys, [0, 0.1, 0.3, 0.4]) == [.start])
    #expect(keys.isRecording)
    #expect(press(&keys, [5, 5.1]) == [.finish])
    // The press that stopped is not the first of a new pair.
    #expect(press(&keys, [5.2, 5.3]) == [])
}

@Test func theSecondPressCanBeHeldToTalk() throws {
    for mode in [Config.Shortcut.Mode.auto, .hold] {
        var keys = try twiceRouter(mode)
        #expect(press(&keys, [0, 0.1, 0.3, 4]) == [.start, .finish])
    }
}

@Test(arguments: [
    [0, 0.1],
    // Too long apart, and a first press that was held.
    [0, 0.1, 0.9, 1],
    [0, 0.8, 0.9, 1],
])
func anythingElseDoesNotStart(times: [Double]) throws {
    var keys = try twiceRouter()
    #expect(press(&keys, times) == [])
}

@Test func aKeyBetweenThePressesDoesNotStart() throws {
    var keys = try twiceRouter()
    _ = keys.handle(control(true), at: 0)
    #expect(keys.handle(KeyInput(.down, code: 8, modifiers: [.control]), at: 0.05) == .init())
    _ = keys.handle(control(false), at: 0.1)
    #expect(keys.handle(control(true), at: 0.2) == .init())
}

@Test func anotherModifierWithItDoesNotStart() throws {
    var keys = try twiceRouter()
    _ = press(&keys, [0, 0.1])
    let both = KeyInput(.modifiersChanged, code: 59, pressed: true, modifiers: [.control, .command])
    #expect(keys.handle(both, at: 0.2) == .init())
}

@Test func pressingTwiceIsOnlyForAModifierKey() throws {
    let config = try Config(yaml: "shortcut:\n  key: f13\n  press_twice: true")
    #expect(!config.shortcut.startsOnSecondPress)
    var keys = try KeyRouter(config: config)
    #expect(keys.handle(KeyInput(.down, code: 105), at: 0).action == .start)
}

@Test func theAddWordShortcutIsHiddenAndNotWhileRecording() throws {
    var keys = try router("right_option")
    let press = KeyInput(.down, code: 13, modifiers: [.control, .command])
    #expect(keys.handle(press, at: 0) == .init(swallow: true, addWord: true))
    #expect(keys.handle(KeyInput(.up, code: 13), at: 0.1) == .init(swallow: true))
    _ = keys.handle(KeyInput(.modifiersChanged, code: 61, pressed: true), at: 1)
    #expect(!keys.handle(press, at: 3).addWord)
}

@Test(arguments: ["right_option", "control+command+v"])
func theAddWordShortcutMustBeItsOwn(key: String) {
    #expect(throws: ConfigError.self) { try Config(yaml: "shortcut:\n  add_word_key: \(key)") }
}
