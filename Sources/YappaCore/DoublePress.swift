import Foundation

/// Tells when a modifier key was pressed twice in quick succession, with nothing else in between.
public struct DoublePress: Sendable {
    /// The longest wait between letting go and pressing again.
    public static let window: TimeInterval = 0.4

    private var down: TimeInterval?
    private var tapped: TimeInterval?

    public init() {}

    /// Whether this event is the second press of `key`.
    public mutating func handle(_ input: KeyInput, key: Int, at time: TimeInterval) -> Bool {
        switch input.kind {
        case .down: interrupt()
        case .up: break
        case .modifiersChanged where input.code != key:
            if input.pressed { interrupt() }
        case .modifiersChanged where input.pressed:
            // Another modifier held with it makes it part of a combination.
            guard input.modifiers.count <= 1 else {
                interrupt()
                return false
            }
            if let tapped, time - tapped <= Self.window {
                interrupt()
                return true
            }
            tapped = nil
            down = time
        case .modifiersChanged:
            // A long press is not a tap.
            if let down, time - down < Recording.tapThreshold { tapped = time }
            down = nil
        }
        return false
    }

    private mutating func interrupt() {
        down = nil
        tapped = nil
    }
}
