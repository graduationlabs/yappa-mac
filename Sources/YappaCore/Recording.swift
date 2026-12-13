import Foundation

/// When recording starts and ends. Pure, so every rule can be tested without a keyboard.
public struct Recording: Sendable {
    public enum Event: Sendable {
        case shortcutDown, shortcutUp
        case escape, cleanupKey, reviewKey, otherKey
        /// Nothing was said for the whole silence timeout.
        case silence
    }

    public enum Action: Equatable, Sendable {
        case start, finish, cancel, toggleCleanup, toggleReview
    }

    private enum State: Equatable {
        case idle
        /// Recording with the shortcut still down.
        case held(since: TimeInterval)
        /// Recording after a tap, until the next press.
        case latched
    }

    /// Presses shorter than this are a tap.
    public static let tapThreshold: TimeInterval = 0.35
    /// Another key this soon after a modifier shortcut means it was used for typing.
    public static let chordWindow: TimeInterval = 1

    private let mode: Config.Shortcut.Mode
    private var state = State.idle

    public init(mode: Config.Shortcut.Mode) {
        self.mode = mode
    }

    public var isRecording: Bool { state != .idle }

    /// Forgets a recording that was not allowed to start.
    public mutating func reset() {
        state = .idle
    }

    public mutating func handle(_ event: Event, at time: TimeInterval) -> Action? {
        switch (event, state) {
        case (.shortcutDown, .idle):
            state = mode == .tap ? .latched : .held(since: time)
            return .start
        case (.shortcutDown, .latched):
            state = .idle
            return .finish
        case (.shortcutUp, .held(let since)):
            let short = time - since < Self.tapThreshold
            if short && mode == .auto {
                state = .latched
                return nil
            }
            state = .idle
            return short ? .cancel : .finish
        // While the shortcut is held, silence is just a pause.
        case (.silence, .latched):
            state = .idle
            return .finish
        case (.escape, .held), (.escape, .latched):
            state = .idle
            return .cancel
        case (.cleanupKey, .held), (.cleanupKey, .latched):
            return .toggleCleanup
        case (.reviewKey, .held), (.reviewKey, .latched):
            return .toggleReview
        case (.otherKey, .held(let since)) where time - since < Self.chordWindow:
            state = .idle
            return .cancel
        default:
            return nil
        }
    }
}
