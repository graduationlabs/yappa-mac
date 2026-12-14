import Foundation
import Yams

/// Learning spellings from what the user selects and from what they change in review.
public enum WordLearning {
    /// How alike two words or phrases must be for one to be taken as a mishearing of the other.
    static let alike = 0.65
    /// A selection or a correction longer than this is a sentence, not a name.
    static let words = 4
    static let characters = 60

    /// The letters and digits alone, without capitals or accents.
    private static func bare(_ text: String) -> [Character] {
        Array(
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .filter { $0.isLetter || $0.isNumber })
    }

    /// From 0 to 1: twice the letters the two have in common, in order, over the letters in both.
    public static func likeness(_ one: String, _ other: String) -> Double {
        let (a, b) = (bare(one), bare(other))
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        let common = a.count - b.difference(from: a).removals.count
        return Double(2 * common) / Double(a.count + b.count)
    }

    private static func split(_ text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            .filter { !$0.isEmpty }
    }

    /// The selection as a name to add, or nil if it is too long or not one.
    public static func name(from selection: String) -> String? {
        // A copy of a whole line ends in a new line, as when nothing was selected in a code editor.
        guard !selection.contains(where: \.isNewline) else { return nil }
        let parts = split(selection)
        let name = parts.joined(separator: " ")
        guard !parts.isEmpty, parts.count <= words, name.count <= characters,
            name.contains(where: \.isLetter)
        else { return nil }
        return name
    }

    /// The words in `text` that were most likely meant to be `name`. Nil if it is there already, or if
    /// nothing is like it.
    public static func heard(as name: String, in text: String) -> String? {
        let parts = split(text)
        let longest = min(split(name).count + 1, parts.count)
        guard longest > 0 else { return nil }
        var best: (words: String, likeness: Double)?
        for length in 1...longest {
            for start in 0...(parts.count - length) {
                let candidate = parts[start..<(start + length)].joined(separator: " ")
                if candidate.caseInsensitiveCompare(name) == .orderedSame { return nil }
                let score = likeness(candidate, name)
                // Only a better one replaces it, so that of two alike the shorter stays.
                if score >= alike, score > best?.likeness ?? 0 { best = (candidate, score) }
            }
        }
        return best?.words
    }

    public struct Correction: Codable, Hashable, Sendable {
        public var heard: String
        public var spelled: String

        public init(heard: String, spelled: String) {
            self.heard = heard
            self.spelled = spelled
        }
    }

    /// The names that were put right between the text as shown and as edited. `isOrdinary` says whether a
    /// word is one any dictionary has: such a change is wording or grammar, not a name.
    public static func corrections(
        from shown: String, to edited: String, isOrdinary: (String) -> Bool
    ) -> [Correction] {
        let (before, after) = (split(shown), split(edited))
        var removed: Set<Int> = []
        var inserted: Set<Int> = []
        for change in after.difference(from: before) {
            switch change {
            case .remove(let offset, _, _): removed.insert(offset)
            case .insert(let offset, _, _): inserted.insert(offset)
            }
        }
        // Walks both texts together, so that each run of removed words meets what took its place.
        var found: [Correction] = []
        var (i, j) = (0, 0)
        while i < before.count || j < after.count {
            var old: [String] = []
            var new: [String] = []
            while i < before.count, removed.contains(i) {
                old.append(before[i])
                i += 1
            }
            while j < after.count, inserted.contains(j) {
                new.append(after[j])
                j += 1
            }
            if old.isEmpty && new.isEmpty {
                i += 1
                j += 1
                continue
            }
            let heard = old.joined(separator: " ")
            guard (1...words).contains(old.count), let spelled = name(from: new.joined(separator: " ")),
                bare(heard) != bare(spelled), likeness(heard, spelled) >= alike,
                !split(spelled).allSatisfy({ isOrdinary($0.lowercased()) })
            else { continue }
            found.append(Correction(heard: heard, spelled: spelled))
        }
        return found
    }
}

/// How often each correction was made in review, kept in a file beside the name dictionary.
public struct CorrectionLog {
    struct Entry: Codable, Equatable {
        var heard: String
        var spelled: String
        var times: Int
        var declined: Bool
    }

    /// Old corrections that never came up again make way for new ones.
    private static let most = 200

    public let file: URL

    public static var defaultFile: URL {
        NameDictionary.defaultFile.deletingLastPathComponent().appending(path: "corrections.yaml")
    }

    public init(file: URL = defaultFile) {
        self.file = file
    }

    private func entries() throws -> [Entry] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let text = try String(contentsOf: file, encoding: .utf8)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return [] }
        return try YAMLDecoder().decode([Entry].self, from: text)
    }

    private func save(_ entries: [Entry]) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try YAMLEncoder().encode(Array(entries.suffix(Self.most)))
            .write(to: file, atomically: true, encoding: .utf8)
    }

    private func matches(_ entry: Entry, _ correction: WordLearning.Correction) -> Bool {
        entry.heard.caseInsensitiveCompare(correction.heard) == .orderedSame
            && entry.spelled == correction.spelled
    }

    /// Counts one review's corrections, and returns the one to ask about: made before, and never declined.
    public func note(_ corrections: [WordLearning.Correction]) throws -> WordLearning.Correction? {
        guard !corrections.isEmpty else { return nil }
        var entries = try entries()
        var ask: WordLearning.Correction?
        for correction in Set(corrections).sorted(by: { $0.heard < $1.heard }) {
            var entry =
                entries.first { matches($0, correction) }
                ?? Entry(heard: correction.heard, spelled: correction.spelled, times: 0, declined: false)
            entry.times += 1
            entries.removeAll { matches($0, correction) }
            entries.append(entry)
            if entry.times >= 2 && !entry.declined && ask == nil { ask = correction }
        }
        try save(entries)
        return ask
    }

    /// Keeps the answer: a yes is in the dictionary from now on, and a no is not asked again.
    public func answer(_ correction: WordLearning.Correction, add: Bool) throws {
        var entries = try entries()
        if add {
            entries.removeAll { matches($0, correction) }
        } else {
            for index in entries.indices where matches(entries[index], correction) {
                entries[index].declined = true
            }
        }
        try save(entries)
    }
}
