import Foundation
import NaturalLanguage

/// A model that makes a dictation read well.
public protocol CleanupModel: Sendable {
    /// Why it cannot be used now, or nil if it can.
    var unavailable: String? { get }
    func supports(_ language: Locale.Language) -> Bool
    func clean(_ text: String) async throws -> String
}

/// Cleans one dictation: the fillers by rule, then the model, whose answer is checked.
public struct Cleanup: Sendable {
    public enum Outcome: Equatable, Sendable {
        case cleaned(String)
        /// The model was not asked, and the text stays as it is. The reason is for the log.
        case skipped(String)
        /// The model was asked and gave nothing to use. The reason is for the log, and holds no words.
        case failed(String)
    }

    public static let limit = Duration.seconds(5)
    /// How sure the guess must be before a language counts as unsupported.
    private static let sureness = 0.8

    private let model: any CleanupModel
    private let limit: Duration

    public init(model: any CleanupModel, limit: Duration = Cleanup.limit) {
        self.model = model
        self.limit = limit
    }

    public func run(_ text: String) async -> Outcome {
        if let reason = model.unavailable { return .skipped(reason) }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let guess = recognizer.languageHypotheses(withMaximum: 1).first
        if let guess, guess.value >= Self.sureness,
            !model.supports(Locale.Language(identifier: guess.key.rawValue))
        {
            return .skipped("the model does not support the language '\(guess.key.rawValue)'")
        }
        // "um" is a word in German ("um drei Uhr") and Portuguese, so the rule leaves them to the model.
        let plain = [.german, .portuguese].contains(guess?.key) ? text : Self.withoutFillers(text)
        guard plain.contains(where: { $0.isLetter || $0.isNumber }) else {
            return .skipped("there is nothing but fillers")
        }
        switch await answer(to: plain) {
        case nil: return .failed("it took too long")
        case .failure(let error):
            // Not the error's description, which may quote what was said.
            let error = error as NSError
            return .failed("the model failed (\(error.domain) \(error.code))")
        case .success(let answer):
            let cleaned = Self.unwrapped(answer)
            if cleaned.isEmpty { return .failed("the answer was empty") }
            if Double(cleaned.count) > 2.5 * Double(text.count) { return .failed("the answer was too long") }
            return .cleaned(cleaned)
        }
    }

    /// The model's answer, or nil when the time is up. A task group would wait for a model call that ignores
    /// cancellation, so the two are separate tasks and the first to report wins.
    private func answer(to text: String) async -> Result<String, any Error>? {
        let (stream, first) = AsyncStream<Result<String, any Error>?>.makeStream()
        let model = self.model
        let limit = self.limit
        let call = Task {
            do {
                first.yield(.success(try await model.clean(text)))
            } catch {
                first.yield(.failure(error))
            }
        }
        let timer = Task {
            try await Task.sleep(for: limit)
            first.yield(nil)
        }
        defer {
            call.cancel()
            timer.cancel()
        }
        var reports = stream.makeAsyncIterator()
        return await reports.next() ?? nil
    }

    /// Removes "um", "uh" and "erm", with the commas that went with them.
    public static func withoutFillers(_ text: String) -> String {
        var kept: [String] = []
        for word in text.split(separator: " ") {
            let bare = word.trimmingCharacters(in: .punctuationCharacters).lowercased()
            guard ["um", "uh", "erm"].contains(bare) else {
                kept.append(String(word))
                continue
            }
            // A filler that ended the sentence leaves its mark to the word before.
            if let mark = word.last, ".?!".contains(mark), var last = kept.popLast() {
                if last.hasSuffix(",") { last.removeLast() }
                if let end = last.last, !".?!".contains(end) { last.append(mark) }
                kept.append(last)
            }
        }
        return kept.joined(separator: " ")
    }

    /// Takes off code fences and quotes that are around the whole answer.
    public static func unwrapped(_ answer: String) -> String {
        var text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        for (open, close) in [("```", "```"), ("\"\"\"", "\"\"\""), ("\"", "\""), ("“", "”")] {
            guard text.count >= open.count + close.count, text.hasPrefix(open), text.hasSuffix(close) else {
                continue
            }
            var inside = String(text.dropFirst(open.count).dropLast(close.count))
            // Quotes that are also used inside belong to the words.
            if inside.contains(open) || inside.contains(close) { continue }
            // The line that opens a fence may name a language.
            if open == "```", let end = inside.firstIndex(of: "\n"), !inside[..<end].contains(" ") {
                inside = String(inside[end...])
            }
            text = inside.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }
}
