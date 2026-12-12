import Foundation

/// The line that ends everything Yapper displays.
public enum SignOff {
    private static let dim = "\u{1B}[2m"
    private static let reset = "\u{1B}[0m"

    /// `terminal` is false when output is piped or exported, which gets no sign-off.
    public static func appended(to text: String, terminal: Bool, date: Date = .now) -> String {
        guard terminal else { return text }
        let year = Calendar(identifier: .gregorian).component(.year, from: date)
        let line = "a \(dim)[\(reset)graduation labs.\(dim)]\(reset) production, \(year)."
        return "\(text.trimmingSuffix(while: \.isNewline))\n\n\(line)"
    }
}

extension String {
    fileprivate func trimmingSuffix(while predicate: (Character) -> Bool) -> Substring {
        var result = self[...]
        while let last = result.last, predicate(last) { result = result.dropLast() }
        return result
    }
}
