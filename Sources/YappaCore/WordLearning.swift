import Foundation

/// Learning spellings from what the user selects.
public enum WordLearning {
    /// How alike two words or phrases must be for one to be taken as a mishearing of the other.
    static let alike = 0.65
    /// A selection longer than this is a sentence, not a name.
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

    /// A spelling to keep, with what the speech model wrote for it if that is known.
    public struct Learned: Equatable, Sendable {
        public var spelled: String
        public var heard: String?

        public init(_ spelled: String, heard: String? = nil) {
            self.spelled = spelled
            self.heard = heard
        }
    }

    /// The most that is read from a selection: a few paragraphs.
    static let longest = 1_000

    /// What to learn from a selection, given the last dictation. A selection with several names put right, such
    /// as a corrected sentence, gives each of them: the words that no dictionary has and that something in the
    /// dictation is like. Otherwise a short selection is one name. `isOrdinary` says whether a word is one any
    /// dictionary has.
    public static func learned(
        from selection: String, after text: String, isOrdinary: (String) -> Bool
    ) -> [Learned] {
        // A copy of a whole line ends in a new line, as when nothing was selected in a code editor.
        guard selection.count <= longest, selection.last?.isNewline != true else { return [] }
        let selected = split(selection).map(withoutPossessive)
        let dictated = split(text).map(withoutPossessive).joined(separator: " ")
        var found: [Learned] = []
        for word in selected
        where word.contains(where: \.isLetter) && !isOrdinary(word.lowercased())
            && !found.contains(where: { $0.spelled == word })
        {
            guard let heard = heard(as: word, in: dictated),
                // A word that is still in the selection was not a mistake.
                !selected.contains(where: { $0.caseInsensitiveCompare(heard) == .orderedSame })
            else { continue }
            found.append(Learned(word, heard: heard))
        }
        if found.count > 1 { return found }
        if let name = name(from: selection) { return [Learned(name, heard: heard(as: name, in: text))] }
        return found
    }

    private static func withoutPossessive(_ word: String) -> String {
        word.hasSuffix("'s") || word.hasSuffix("’s") ? String(word.dropLast(2)) : word
    }
}
