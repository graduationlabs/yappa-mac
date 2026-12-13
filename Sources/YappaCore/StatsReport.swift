import Foundation

/// The text `yappa stats` shows.
public struct StatsReport: Sendable {
    public let rows: [StatsRow]
    public let typingWPM: Int

    public init(rows: [StatsRow], typingWPM: Int) {
        self.rows = rows
        self.typingWPM = typingWPM
    }

    public var dictations: Int { rows.reduce(0) { $0 + $1.dictations } }
    public var words: Int { rows.reduce(0) { $0 + $1.words } }
    public var seconds: Double { rows.reduce(0) { $0 + $1.seconds } }
    public var cancelled: Int { rows.reduce(0) { $0 + $1.cancelled } }
    public var typingSeconds: Double { Double(words) / Double(typingWPM) * 60 }
    /// Never below zero: a slow dictation saves nothing.
    public var savedSeconds: Double { max(0, typingSeconds - seconds) }
    public var spokenWPM: Int { seconds > 0 ? Int((Double(words) / seconds * 60).rounded()) : 0 }

    public static func duration(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        if total < 60 { return "\(total) s" }
        if total < 3600 { return "\(Int((Double(total) / 60).rounded())) min" }
        let minutes = Int((Double(total) / 60).rounded())
        return "\(minutes / 60) h \(minutes % 60) min"
    }

    /// `color` is false when the output is piped.
    public func text(title: String, color: Bool) -> String {
        guard dictations + cancelled > 0 else { return "\(title)\n\nNothing recorded yet." }
        var lines = [
            title, "",
            "Dictations   \(dictations)",
            "Words        \(words)",
            "Speaking     \(Self.duration(seconds)) (\(spokenWPM) words a minute)",
            "Typing       \(Self.duration(typingSeconds)) at \(typingWPM) words a minute",
            "Time saved   \(Self.duration(savedSeconds))",
            "Cancelled    \(cancelled)",
        ]
        let runs = rows.reduce(0) { $0 + $1.cleanupRuns }
        if runs > 0 {
            lines.append("Cleanup      \(runs) runs, \(rows.reduce(0) { $0 + $1.cleanupFailures }) failed")
        }
        if words > 0 {
            let days = Dictionary(grouping: rows, by: \.date).map {
                ($0.key, $0.value.reduce(0) { $0 + $1.words })
            }
            let apps = Dictionary(grouping: rows, by: \.app)
                .map { ($0.key.rawValue, $0.value.reduce(0) { $0 + $1.words }) }
            lines += ["", "Words per day"] + Self.bars(days.sorted { $0.0 < $1.0 }, color: color)
            lines += ["", "Words by app"]
            lines += Self.bars(apps.sorted { ($1.1, $0.0) < ($0.1, $1.0) }, color: color)
        }
        return lines.joined(separator: "\n")
    }

    private static func bars(_ values: [(String, Int)], color: Bool) -> [String] {
        let shown = values.filter { $0.1 > 0 }
        let most = shown.map(\.1).max() ?? 1
        let widest = shown.map(\.0.count).max() ?? 0
        return shown.map { label, value in
            let length = max(1, Int((Double(value) / Double(most) * 30).rounded()))
            var bar = String(repeating: "█", count: length)
            // gl blue, as in the pill.
            if color { bar = "\u{1B}[38;2;92;127;214m\(bar)\u{1B}[0m" }
            return "  \(label.padding(toLength: widest, withPad: " ", startingAt: 0))  \(bar) \(value)"
        }
    }
}
