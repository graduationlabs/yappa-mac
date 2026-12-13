/// The questions of `yappa setup`, one at a time, each with the current answer kept by Return.
public struct SetupFlow {
    public enum Part: CaseIterable, Sendable {
        case speech, cleanup, shortcut, review, numbers, position, colors, typing
    }

    /// The input ended before every question was answered.
    public struct Ended: Error, Equatable {}

    private let read: () -> String?
    private let write: (String) -> Void
    /// A color sample to show beside a color's name. Empty where the terminal has no colors.
    private let swatch: (Config.Pill.Palette) -> String
    private let taken: (KeyCombo) -> Bool

    public init(
        read: @escaping () -> String?, write: @escaping (String) -> Void,
        swatch: @escaping (Config.Pill.Palette) -> String = { _ in "" },
        taken: @escaping (KeyCombo) -> Bool = { _ in false }
    ) {
        self.read = read
        self.write = write
        self.swatch = swatch
        self.taken = taken
    }

    /// Asks about these parts, starting from `config` and changing only what they cover.
    public func run(_ parts: [Part], on config: Config) throws -> Config {
        var config = config
        for part in parts {
            switch part {
            case .speech:
                config.speech.model = try choose(
                    "Speech model", [(.parakeet, "Parakeet"), (.apple, "Apple's speech model")],
                    current: config.speech.model)
            case .cleanup:
                config.cleanup.enabled = try yes(
                    "Clean up what you say, with Apple's on-device model?", current: config.cleanup.enabled)
            case .shortcut:
                config = try shortcut(config)
                config.shortcut.mode = try choose(
                    "Recording mode",
                    [
                        (.auto, "Auto: hold while you talk, or tap to start and stop"),
                        (.hold, "Hold: records while held"), (.tap, "Tap: press to start and to stop"),
                    ], current: config.shortcut.mode)
            case .review:
                config.review = try yes(
                    "Read over the words before they are inserted?", current: config.review)
            case .numbers:
                config.numbers = try yes(
                    "Write spoken numbers as digits? Works in English, German, Spanish and French only.",
                    current: config.numbers)
            case .position:
                config.pill.position = try choose(
                    "Where the pill opens",
                    [(.top, "Top"), (.bottom, "Bottom"), (.floating, "Floating, under your text cursor")],
                    current: config.pill.position)
            case .colors:
                let names: [(Config.Pill.Palette, String)] = [
                    (.glBlue, "GL Blue"), (.pastelBlue, "Pastel Blue"), (.pastelOchre, "Pastel Ochre"),
                    (.pastelSienna, "Pastel Sienna"),
                ]
                config.pill.color = try choose(
                    "The pill's color", names.map { ($0.0, swatch($0.0) + $0.1) }, current: config.pill.color)
            case .typing:
                config.stats.typingWPM = try number(
                    "Your typing speed in words per minute, to estimate time saved",
                    current: config.stats.typingWPM)
            }
        }
        return config
    }

    private func answer() throws -> String {
        guard let line = read() else { throw Ended() }
        return String(line.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }

    private func choose<Value: Equatable>(_ question: String, _ options: [(Value, String)], current: Value)
        throws -> Value
    {
        let kept = (options.firstIndex { $0.0 == current } ?? 0) + 1
        write("\n\(question)")
        for (index, option) in options.enumerated() { write("  \(index + 1)) \(option.1)") }
        while true {
            write("Number, or Return for \(kept):")
            let text = try answer()
            if text.isEmpty { return options[kept - 1].0 }
            if let number = Int(text), options.indices.contains(number - 1) { return options[number - 1].0 }
        }
    }

    private func yes(_ question: String, current: Bool) throws -> Bool {
        write("\n\(question)")
        while true {
            write(current ? "[Y/n]" : "[y/N]")
            switch try answer().lowercased() {
            case "": return current
            case "y", "yes": return true
            case "n", "no": return false
            default: continue
            }
        }
    }

    private func number(_ question: String, current: Int) throws -> Int {
        write("\n\(question)")
        while true {
            write("A number, or Return for \(current):")
            let text = try answer()
            if text.isEmpty { return current }
            if let number = Int(text), number > 0 { return number }
        }
    }

    private func shortcut(_ config: Config) throws -> Config {
        write("\nThe dictation shortcut, such as right_option, control+space or f13")
        while true {
            write("Keys, or Return for \(config.shortcut.key):")
            let text = try answer()
            if text.isEmpty { return config }
            do {
                var next = config
                let combo = try KeyCombo(text)
                next.shortcut.key = combo.text
                _ = try Config(yaml: next.yaml())
                if taken(combo) { write("macOS already uses that. It was taken anyway.") }
                return next
            } catch {
                write("\(error)")
            }
        }
    }
}
