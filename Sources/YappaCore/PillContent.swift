/// What the pill shows. Pure, so it can be tested without a screen.
public struct PillContent: Equatable, Sendable {
    public static let maxLines = 4
    /// More while the words are being read over and edited.
    public static let reviewLines = 10

    /// What the pill says when there is nothing more to hear.
    public enum Message: Equatable, Sendable {
        case inserted, copied, password, cleaning, cleanupFailed
        /// A name went into the dictionary, with how it had been heard if that is known.
        case added(String, heard: String?)
        case selectWord
        case noModel

        public var text: String {
            switch self {
            case .inserted: "Inserted"
            case .copied: "Copied to clipboard"
            case .password: "Password field. Dictation is off here."
            case .cleaning: "Cleaning up"
            case .cleanupFailed: "Cleanup failed"
            case .added(let name, let heard?): "Added \(name), for “\(heard)”"
            case .added(let name, nil): "Added \(name)"
            case .selectWord: "Select a name first"
            case .noModel: "Download a speech model first"
            }
        }

        /// What it says beside the notch, where there is room for one word.
        public var word: String {
            switch self {
            case .inserted: "Inserted"
            case .copied: "Copied"
            case .password: "Password"
            case .cleaning: "Cleaning"
            case .cleanupFailed: "Failed"
            case .added: "Added"
            case .selectWord: "Select"
            case .noModel: "Model"
            }
        }

        /// The pill's width where there is no notch to sit beside.
        public var width: Double {
            switch self {
            case .inserted, .cleaning, .cleanupFailed: 220
            case .copied: 250
            case .password, .added: Double(PillLayout.width)
            case .selectWord: 250
            case .noModel: Double(PillLayout.width)
            }
        }
    }

    public private(set) var message: Message?

    public private(set) var isOpen = false
    public private(set) var words = ""
    /// Whether the words are being cleaned up.
    public var isCleaning: Bool { message == .cleaning }
    /// A label at the end of the first line, saying what the cleanup key just did.
    public enum Badge: Equatable, Sendable {
        case cleanupOn, cleanupOff, reviewOn, reviewOff

        public var text: String {
            switch self {
            case .cleanupOn: "Cleanup on"
            case .cleanupOff: "Cleanup off"
            case .reviewOn: "Review on"
            case .reviewOff: "Review off"
            }
        }
    }

    public private(set) var badge: Badge?
    /// Whether the words are waiting to be read over and edited.
    public private(set) var isReviewing = false
    /// The name the pill is asking whether to add, until it is answered.
    public private(set) var question: String?
    /// Whether the keys that work during a dictation are still named on the first line.
    public private(set) var showsKeys = false

    public init() {}

    public var text: String { words.isEmpty ? "Listening" : words }

    /// A new dictation starts with none of the last one's words.
    public mutating func open() {
        isOpen = true
        words = ""
        message = nil
        badge = nil
        isReviewing = false
        question = nil
        showsKeys = true
    }

    public mutating func hideKeys() {
        showsKeys = false
    }

    /// The words stay up, to be changed, until they are inserted or thrown away.
    public mutating func review(_ words: String) {
        guard isOpen else { return }
        self.words = words
        message = nil
        badge = nil
        showsKeys = false
        isReviewing = true
    }

    public mutating func ask(_ name: String) {
        guard isOpen else { return }
        message = nil
        badge = nil
        showsKeys = false
        question = name
    }

    public mutating func say(_ message: Message) {
        if isOpen { self.message = message }
    }

    public mutating func hear(_ words: String) {
        if isOpen, message == nil, !isReviewing, question == nil { self.words = words }
    }

    /// The talking is over and these words are being cleaned up.
    public mutating func clean(_ words: String) {
        guard isOpen, message == nil else { return }
        self.words = words
        message = .cleaning
    }

    public mutating func mark(_ badge: Badge?) {
        if isOpen { self.badge = badge }
    }

    public mutating func close() {
        isOpen = false
    }

    /// Splits text into lines no wider than `width`. A single word that is wider gets a line of its own.
    public static func lines(of text: String, width: Double, measure: (String) -> Double) -> [String] {
        var lines: [String] = []
        for word in text.split(whereSeparator: \.isWhitespace) {
            if let last = lines.last, measure("\(last) \(word)") <= width {
                lines[lines.count - 1] = "\(last) \(word)"
            } else {
                lines.append(String(word))
            }
        }
        return lines
    }
}
