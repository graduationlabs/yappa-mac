import Foundation

/// Counts the unbroken silence in a dictation. Any speech starts the count again.
public struct SilenceTimer: Sendable {
    private let timeout: TimeInterval
    private var lastSpeech: TimeInterval

    /// A `timeout` of 0 never expires.
    public init(timeout: TimeInterval, start: TimeInterval) {
        self.timeout = timeout
        lastSpeech = start
    }

    public mutating func speech(at time: TimeInterval) {
        lastSpeech = time
    }

    public func expired(at time: TimeInterval) -> Bool {
        timeout > 0 && time - lastSpeech >= timeout
    }
}
