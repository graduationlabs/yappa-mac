import CYappaNumbers
import Foundation
import NaturalLanguage

/// Writes spoken numbers as digits, "twenty five" as "25", in the languages where that works well. It uses
/// NeMo's rules, cut down (see numbers/CHANGES.md). The speech model does not say which language it heard,
/// so each sentence's language is worked out from its words. A language's rules are loaded the first time a
/// sentence in it is seen, which takes under 30 ms, so that memory is only used for what is spoken.
public enum Numbers {
    /// Said to the user wherever the setting is, so that nobody expects it of other languages.
    public static let languages = "English, German, Spanish and French"

    /// The line `yappa start` and `yappa status` print.
    public static func notice(enabled: Bool) -> String {
        enabled
            ? "Spoken numbers are written as digits in \(languages) only."
            : "Spoken numbers are left as words (`numbers: false`)."
    }

    /// The languages whose rules were checked. A sentence in any other is left as it was said.
    private static let supported: [NLLanguage: String] = [
        .english: "en", .german: "de", .spanish: "es", .french: "fr",
    ]
    /// The languages the speech model can write, so that the guess is only among these.
    private static let possible: [NLLanguage] = [
        .english, .german, .spanish, .french, .italian, .portuguese, .dutch, .polish, .russian, .ukrainian,
        .bulgarian, .croatian, .czech, .danish, .finnish, .greek, .hungarian, .romanian, .slovak, .swedish,
    ]
    /// How sure the guess must be before a sentence is touched.
    private static let sureness = 0.8

    public static func written(_ text: String) -> String {
        let sentences = NLTokenizer(unit: .sentence)
        sentences.string = text
        var result = ""
        var end = text.startIndex
        for range in sentences.tokens(for: text.startIndex..<text.endIndex) {
            result += text[end..<range.lowerBound]
            result += sentence(String(text[range]))
            end = range.upperBound
        }
        return result + text[end...]
    }

    /// The rules expect no punctuation, and the library mangles it in French. So only the words between the
    /// marks are converted, and every mark and the space around it are kept as they were.
    private static func sentence(_ text: String) -> String {
        guard let language = language(of: text) else { return text }
        // A mark at the end of a word, or a quote or bracket at the start of one. "3.5" has neither.
        let marks = /\s*[.,;:!?…"“”«»()\[\]¿¡]+(?=\s|$)\s*|(?:^|\s+)[“"«(\[¿¡]+\s*/
        var result = ""
        var start = text.startIndex
        for match in text.matches(of: marks) {
            result += words(text[start..<match.range.lowerBound], language, before: text[match.range])
            result += text[match.range]
            start = match.range.upperBound
        }
        return result + words(text[start...], language, before: "")
    }

    private static func language(of text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = possible
        recognizer.processString(text)
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
            confidence >= sureness
        else { return nil }
        return supported[language]
    }

    private static func words(_ text: Substring, _ language: String, before mark: Substring) -> String {
        let core = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !core.isEmpty, var converted = convert(core, language),
            // The library also turns non-breaking spaces into plain ones: keep the text if no word changed.
            converted.split(whereSeparator: \.isWhitespace) != core.split(whereSeparator: \.isWhitespace)
        else { return String(text) }
        // "two thirty pm." becomes "02:30 p.m." and then the sentence's own period follows: keep one.
        if converted.hasSuffix("."), mark.hasPrefix(".") { converted.removeLast() }
        let leading = text.prefix { $0.isWhitespace }
        let trailing = String(text.reversed().prefix { $0.isWhitespace }.reversed())
        return leading + converted + trailing
    }

    private static func convert(_ text: String, _ language: String) -> String? {
        guard let result = nemo_normalize_sentence_lang(text, language) else { return nil }
        defer { nemo_free_string(result) }
        return String(cString: result)
    }
}
