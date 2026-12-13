import Foundation
import Yams

/// Names and terms spelled the user's way. Known misspellings are replaced in what was dictated.
public struct NameDictionary: Equatable, Sendable {
    public struct Entry: Codable, Hashable, Identifiable, Sendable {
        public var id: Self { self }
        public var spelled: String
        /// How the speech model writes it. Without one, only its capitals are put right.
        public var heard: String?

        public init(_ spelled: String, heard: String? = nil) {
            self.spelled = spelled
            self.heard = heard
        }
    }

    public private(set) var entries: [Entry]

    public init(_ entries: [Entry] = []) {
        self.entries = entries
    }

    public static var defaultFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/yappa/words.yaml")
    }

    /// A missing file is an empty dictionary.
    public static func load(from file: URL = defaultFile) throws -> NameDictionary {
        guard FileManager.default.fileExists(atPath: file.path) else { return NameDictionary() }
        let text = try String(contentsOf: file, encoding: .utf8)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return NameDictionary() }
        return NameDictionary(try YAMLDecoder().decode([Entry].self, from: text))
    }

    public func save(to file: URL = defaultFile) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try YAMLEncoder().encode(entries).write(to: file, atomically: true, encoding: .utf8)
    }

    /// Adds an entry, in place of one heard the same way. An empty spelling is ignored.
    public mutating func add(_ spelled: String, heard: String? = nil) {
        let spelled = spelled.trimmingCharacters(in: .whitespaces)
        let heard = heard?.trimmingCharacters(in: .whitespaces)
        guard !spelled.isEmpty else { return }
        let entry = Entry(spelled, heard: heard?.isEmpty == false ? heard : nil)
        entries.removeAll { Self.key($0) == Self.key(entry) }
        entries.append(entry)
    }

    /// Removes every entry with this spelling. Returns false when there was none.
    @discardableResult
    public mutating func remove(_ spelled: String) -> Bool {
        let count = entries.count
        entries.removeAll { $0.spelled.caseInsensitiveCompare(spelled) == .orderedSame }
        return entries.count < count
    }

    /// Removes exactly this entry, and no other with the same spelling.
    public mutating func remove(_ entry: Entry) {
        entries.removeAll { $0 == entry }
    }

    private static func key(_ entry: Entry) -> String {
        (entry.heard ?? entry.spelled).lowercased()
    }

    /// The text with whole words that match an entry written the user's way, whatever their capitals.
    public func replace(in text: String) -> String {
        let spellings = Dictionary(
            entries.map { (Self.key($0), $0.spelled) }, uniquingKeysWith: { _, last in last })
        guard !spellings.isEmpty else { return text }
        // One pass, longest first, so that one replacement is never replaced again.
        let any = spellings.keys.sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let pattern = "(?<![\\p{L}\\p{N}])(?:\(any))(?![\\p{L}\\p{N}])"
        guard let expression = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return text
        }
        var result = text
        let matches = expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result),
                let spelled = spellings[result[range].lowercased()]
            else { continue }
            result.replaceSubrange(range, with: spelled)
        }
        return result
    }
}
