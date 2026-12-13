/// What the pill shows. Pure, so it can be tested without a screen.
public struct PillContent: Equatable, Sendable {
    public static let maxLines = 4

    /// What the pill says when there is nothing more to hear.
    public enum Message: Equatable, Sendable {
        case inserted, copied, password, cleanupFailed

        public var text: String {
            switch self {
            case .inserted: "Inserted"
            case .copied: "Copied to clipboard"
            case .password: "Password field. Dictation is off here."
            case .cleanupFailed: "Cleanup failed"
            }
        }

        /// What it says beside the notch, where there is room for one word.
        public var word: String {
            switch self {
            case .inserted: "Inserted"
            case .copied: "Copied"
            case .password: "Password"
            case .cleanupFailed: "Failed"
            }
        }

        /// The pill's width where there is no notch to sit beside.
        public var width: Double {
            switch self {
            case .inserted, .cleanupFailed: 220
            case .copied: 250
            case .password: Double(PillLayout.width)
            }
        }
    }

    public private(set) var message: Message?

    public private(set) var isOpen = false
    public private(set) var words = ""
    /// Whether the words are being cleaned up.
    public private(set) var isCleaning = false
    /// A short note at the end of the first line, such as "raw".
    public private(set) var tag: String?

    public init() {}

    public var text: String { words.isEmpty ? "Listening" : words }

    /// A new dictation starts with none of the last one's words.
    public mutating func open() {
        isOpen = true
        words = ""
        message = nil
        isCleaning = false
        tag = nil
    }

    public mutating func say(_ message: Message) {
        if isOpen { self.message = message }
    }

    public mutating func hear(_ words: String) {
        if isOpen, message == nil, !isCleaning { self.words = words }
    }

    /// The talking is over and these words are being cleaned up.
    public mutating func clean(_ words: String) {
        guard isOpen, message == nil else { return }
        self.words = words
        isCleaning = true
    }

    /// The cleanup is over, whatever came of it.
    public mutating func cleaned() {
        isCleaning = false
    }

    public mutating func mark(_ tag: String?) {
        if isOpen { self.tag = tag }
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
