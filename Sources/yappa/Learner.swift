import AppKit
import YappaCore

/// Where learned names are kept, and how to tell a name from an ordinary word.
struct Learner {
    var dictionary = NameDictionary.defaultFile
    /// Whether any dictionary has the word, so that it is not taken for a name in a selected sentence.
    var isOrdinary: @MainActor (String) -> Bool = spellsCorrectly
}

@MainActor
func spellsCorrectly(_ word: String) -> Bool {
    NSSpellChecker.shared.checkSpelling(
        of: word, startingAt: 0, language: "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil
    ).location == NSNotFound
}
