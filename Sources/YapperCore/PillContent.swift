/// What the pill shows. Pure, so it can be tested without a screen.
public struct PillContent: Equatable, Sendable {
    public static let maxLines = 4

    public private(set) var isOpen = false
    public private(set) var words = ""

    public init() {}

    public var text: String { words.isEmpty ? "Listening" : words }

    /// A new dictation starts with none of the last one's words.
    public mutating func open() {
        isOpen = true
        words = ""
    }

    public mutating func hear(_ words: String) {
        if isOpen { self.words = words }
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
