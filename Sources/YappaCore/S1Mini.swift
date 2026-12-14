import Foundation

/// What S1-mini by Superwhisper is, and how it is asked. See docs/design.md.
public enum S1Mini {
    public static let repository = "mlx-community/S1-mini-MLX-8bit"
    public static let revision = "f0d7fe6b2f57e53f454f7da2110412f9820c490e"
    public static let weights = "model.safetensors"
    /// The SHA-256 of the weights at that revision.
    public static let checksum = "2e196d3cab3a6cc0afcbc5b48a81a7ed649441319b16066f490baf3a651ce60b"

    public static let instructions =
        "You are a text normalizer for speech-to-text transcripts. The input begins with a control line "
        + "specifying the styling, structure, and context settings; clean the transcript to match those "
        + "settings and output only the cleaned text."

    public static func message(_ dictation: String) -> String {
        "[Styling: semi-formal] [Structure: lists] [Context: general]\n\(dictation)"
    }

    public static func maxTokens(for dictation: String) -> Int {
        dictation.count / 2 + 100
    }

    /// About 1,000 tokens of English.
    public static let pieceLength = 4_000

    /// Splits a long dictation at sentence ends. A sentence longer than a piece stays whole.
    public static func pieces(of dictation: String, length: Int = pieceLength) -> [String] {
        guard dictation.count > length else { return [dictation] }
        var pieces: [String] = []
        var piece = ""
        dictation.enumerateSubstrings(in: dictation.startIndex..., options: .bySentences) {
            sentence, _, _, _ in
            guard let sentence else { return }
            if !piece.isEmpty && piece.count + sentence.count > length {
                pieces.append(piece)
                piece = ""
            }
            piece += sentence
        }
        pieces.append(piece)
        return pieces.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Puts cleaned pieces together again. A piece with a list in it keeps its own lines.
    public static func joined(_ pieces: [String]) -> String {
        var text = ""
        var previousHadLines = false
        for piece in pieces {
            let hasLines = piece.contains("\n")
            if !text.isEmpty { text += hasLines || previousHadLines ? "\n" : " " }
            text += piece
            previousHadLines = hasLines
        }
        return text
    }
}
