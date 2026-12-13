/// Reads the next key or combination pressed, to make it a shortcut.
public struct KeyCapture: Sendable {
    public enum Outcome: Equatable, Sendable {
        case waiting
        case captured(KeyCombo)
        case cancelled
    }

    private var held: Int?

    public init() {}

    /// The outcome so far, and whether to hide the key from the focused app.
    public mutating func handle(_ input: KeyInput) -> (outcome: Outcome, swallow: Bool) {
        switch input.kind {
        case .down:
            held = nil
            if input.code == KeyCombo.code(for: "escape") { return (.cancelled, true) }
            return (.captured(KeyCombo(modifiers: input.modifiers, code: input.code)), true)
        case .modifiersChanged:
            // A modifier counts when it is released with nothing else pressed.
            if input.pressed {
                held = input.code
            } else if held == input.code {
                return (.captured(KeyCombo(code: input.code)), true)
            }
            return (.waiting, true)
        case .up:
            return (.waiting, false)
        }
    }
}
