import Foundation

/// One key event from the system, without the system types.
public struct KeyInput: Sendable {
    public enum Kind: Sendable { case down, up, modifiersChanged }

    public var kind: Kind
    public var code: Int
    /// For `modifiersChanged`, whether this key is now down.
    public var pressed: Bool
    public var modifiers: Set<Modifier>
    public var isRepeat: Bool
    /// When the key moved, in seconds since the Mac started. It can be well before the event is handled:
    /// opening the microphone the first time holds everything up.
    public var time: TimeInterval?

    public init(
        _ kind: Kind, code: Int, pressed: Bool = false, modifiers: Set<Modifier> = [], isRepeat: Bool = false,
        time: TimeInterval? = nil
    ) {
        self.kind = kind
        self.code = code
        self.pressed = pressed
        self.modifiers = modifiers
        self.isRepeat = isRepeat
        self.time = time
    }
}

/// Turns key events into recording actions, and says which keys the focused app must not see.
public struct KeyRouter: Sendable {
    public struct Result: Equatable, Sendable {
        public var action: Recording.Action?
        public var swallow: Bool
        /// The last dictation is wanted again.
        public var pasteLast: Bool
        /// The selected word is to go in the name dictionary.
        public var addWord: Bool

        public init(
            action: Recording.Action? = nil, swallow: Bool = false, pasteLast: Bool = false,
            addWord: Bool = false
        ) {
            self.action = action
            self.swallow = swallow
            self.pasteLast = pasteLast
            self.addWord = addWord
        }
    }

    private let shortcut: KeyCombo
    private let pasteLast: KeyCombo
    private let addWord: KeyCombo
    private let cleanupCode: Int?
    private let reviewCode: Int?
    private var recording: Recording
    private let startsOnSecondPress: Bool
    private var twice = DoublePress()
    /// Keys whose press was hidden, so that their release is hidden too.
    private var hidden: Set<Int> = []

    public init(config: Config) throws {
        shortcut = try KeyCombo(config.shortcut.key)
        pasteLast = try KeyCombo(config.shortcut.pasteLastKey)
        addWord = try KeyCombo(config.shortcut.addWordKey)
        cleanupCode = KeyCombo.code(for: config.shortcut.cleanupKey)
        reviewCode = KeyCombo.code(for: config.shortcut.reviewKey)
        recording = Recording(mode: config.shortcut.mode)
        startsOnSecondPress = config.shortcut.startsOnSecondPress
    }

    public var isRecording: Bool { recording.isRecording }

    /// Forgets a recording that was not allowed to start.
    public mutating func reset() {
        recording.reset()
    }

    /// The silence timeout ran out.
    public mutating func silence(at time: TimeInterval) -> Recording.Action? {
        recording.handle(.silence, at: time)
    }

    public mutating func handle(_ input: KeyInput, at time: TimeInterval) -> Result {
        // Only starting takes two presses; a recording is stopped with one.
        if startsOnSecondPress, !recording.isRecording {
            let second = twice.handle(input, key: shortcut.code, at: time)
            if input.kind == .modifiersChanged && !second { return Result() }
        }
        switch input.kind {
        case .modifiersChanged:
            guard shortcut.isModifierKey, input.code == shortcut.code else { return Result() }
            let event: Recording.Event = input.pressed ? .shortcutDown : .shortcutUp
            return Result(action: recording.handle(event, at: time))
        case .up:
            let wasHidden = hidden.remove(input.code) != nil
            if wasHidden && input.code == shortcut.code {
                return Result(action: recording.handle(.shortcutUp, at: time), swallow: true)
            }
            return Result(swallow: wasHidden)
        case .down:
            if input.isRepeat { return Result(swallow: hidden.contains(input.code)) }
            if !recording.isRecording, input.code == pasteLast.code, input.modifiers == pasteLast.modifiers {
                hidden.insert(input.code)
                return Result(swallow: true, pasteLast: true)
            }
            if !recording.isRecording, input.code == addWord.code, input.modifiers == addWord.modifiers {
                hidden.insert(input.code)
                return Result(swallow: true, addWord: true)
            }
            if !shortcut.isModifierKey, input.code == shortcut.code, input.modifiers == shortcut.modifiers {
                hidden.insert(input.code)
                return Result(action: recording.handle(.shortcutDown, at: time), swallow: true)
            }
            guard recording.isRecording else { return Result() }
            let event: Recording.Event =
                switch input.code {
                case 53: .escape
                case cleanupCode: .cleanupKey
                case reviewCode: .reviewKey
                default: .otherKey
                }
            // Only a modifier shortcut can be mistaken for typing.
            if event == .otherKey && !shortcut.isModifierKey { return Result() }
            let action = recording.handle(event, at: time)
            let swallow = event != .otherKey
            if swallow { hidden.insert(input.code) }
            return Result(action: action, swallow: swallow)
        }
    }
}
