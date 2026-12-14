/// Where a model is on its way to being usable, to show in the app.
public enum ModelStatus: Equatable, Sendable {
    /// Not on the Mac. Nothing is downloaded until the user asks.
    case needed
    /// The part that has arrived, from 0 to 1.
    case downloading(Double)
    case preparing
    case ready
    case failed

    /// Whether there is still something to wait for or to know about.
    public var isNews: Bool { self != .ready }

    public var text: String {
        switch self {
        case .needed: "Not downloaded"
        case .downloading(let part): "Downloading… \(Int((min(max(part, 0), 1) * 100).rounded(.down)))%"
        case .preparing: "Preparing…"
        case .ready: "Ready"
        case .failed: "Download or loading failed. Try again."
        }
    }
}

/// A model was needed that the user has not downloaded.
public struct ModelNotDownloaded: Error {
    public init() {}
}
