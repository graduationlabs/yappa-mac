/// How `yappa setup` asks. The program draws these with Noora; the tests answer them from a script.
public protocol SetupScreen {
    /// The index of the option picked from a list, which starts on `current`.
    func pick(_ title: String, _ question: String, note: String?, options: [String], current: Int) -> Int
    func confirm(_ title: String, _ question: String, note: String?, current: Bool) -> Bool
    /// A line of text. Return alone gives `current`, and it is asked again until `problem` finds none.
    func ask(
        _ title: String, _ question: String, note: String?, current: String,
        problem: @escaping (String) -> String?
    ) -> String
    /// Something to do or to know, with no answer.
    func tell(_ message: String)
    func warn(_ message: String)
    /// Shows a spinner until `ready`, for at most `seconds`. Whether it became ready.
    func wait(_ message: String, done: String, seconds: Double, until ready: @escaping () -> Bool) -> Bool
    /// A color sample to show before a color's name.
    func swatch(_ color: UInt32) -> String
}

/// The questions of `yappa setup`, one at a time, each starting on the current answer.
public struct SetupFlow {
    public enum Part: CaseIterable, Sendable {
        case permissions, speech, cleanup, shortcut, mode, review, numbers, position, colors, typing
    }

    public enum Permission: String, Sendable, CaseIterable {
        case microphone = "Microphone"
        case accessibility = "Accessibility"
    }

    /// What setup needs from the Mac.
    public struct Mac {
        /// Whether the running Yappa has this permission.
        public var granted: @Sendable (Permission) -> Bool
        public var openSettings: (Permission) -> Void
        /// Whether this terminal may read the keyboard, to take a shortcut by pressing it.
        public var canReadKeys: Bool
        /// The next keys pressed, or nil if Escape.
        public var capture: () -> KeyCombo?
        /// Waits for this shortcut, letting other apps see it too. False if Escape.
        public var pressed: (KeyCombo, _ twice: Bool) -> Bool
        /// Whether macOS already uses it.
        public var taken: (KeyCombo) -> Bool

        public init(
            granted: @escaping @Sendable (Permission) -> Bool = { _ in true },
            openSettings: @escaping (Permission) -> Void = { _ in }, canReadKeys: Bool = false,
            capture: @escaping () -> KeyCombo? = { nil },
            pressed: @escaping (KeyCombo, Bool) -> Bool = { _, _ in true },
            taken: @escaping (KeyCombo) -> Bool = { _ in false }
        ) {
            self.granted = granted
            self.openSettings = openSettings
            self.canReadKeys = canReadKeys
            self.capture = capture
            self.pressed = pressed
            self.taken = taken
        }
    }

    private let screen: any SetupScreen
    private let mac: Mac

    public init(_ screen: any SetupScreen, mac: Mac = Mac()) {
        self.screen = screen
        self.mac = mac
    }

    /// Asks about these parts, starting from `config` and changing only what they cover.
    public func run(_ parts: [Part], on config: Config) -> Config {
        var config = config
        for part in parts {
            switch part {
            case .permissions:
                permissions()
            case .speech:
                config.speech.model = pick(
                    "Speech model", "Which model should turn your speech into text?",
                    [(.parakeet, "Parakeet (recommended)"), (.apple, "Apple's, built into macOS")],
                    current: config.speech.model)
            case .cleanup:
                config.cleanup.enabled = screen.confirm(
                    "Cleanup", "Clean up what you say?",
                    note: "Removes fillers and tidies English sentences, on this Mac.",
                    current: config.cleanup.enabled)
                if config.cleanup.enabled {
                    config.cleanup.model = pick(
                        "Cleanup", "Which model should clean it up?",
                        [
                            (.s1Mini, "S1-mini by Superwhisper (recommended, 645 MB download)"),
                            (.apple, "Apple's, built into macOS; needs Apple Intelligence"),
                        ], current: config.cleanup.model)
                }
            case .shortcut:
                config = shortcut(config)
            case .mode:
                config.shortcut.mode = pick(
                    "Recording", "How should the shortcut record?",
                    [
                        (.auto, "Auto: hold to talk, or tap on and off"),
                        (.hold, "Hold: records while you hold the key"),
                        (.tap, "Tap: tap to start, tap to stop"),
                    ], current: config.shortcut.mode)
            case .review:
                config.review = screen.confirm(
                    "Review", "Read over your words before they are inserted?", note: nil,
                    current: config.review)
            case .numbers:
                config.numbers = screen.confirm(
                    "Numbers", "Write spoken numbers as digits?",
                    note: "\"twenty five\" as \"25\". English, German, Spanish and French only.",
                    current: config.numbers)
            case .position:
                config.pill.position = pick(
                    "Pill", "Where should the dictation pill open?",
                    [
                        (.top, "Top, from the notch"), (.bottom, "Bottom, above the edge"),
                        (.floating, "Floating, under your text cursor"),
                    ], current: config.pill.position)
            case .colors:
                let names: [(Config.Pill.Palette, String)] = [
                    (.pastelGreen, "Pastel Green"), (.pastelBlue, "Pastel Blue"),
                    (.pastelOchre, "Pastel Ochre"),
                    (.pastelSienna, "Pastel Sienna"),
                ]
                config.pill.color = pick(
                    "Color", "Which color should the pill glow?",
                    names.map { ($0.0, screen.swatch($0.0.gradient.1) + $0.1) }, current: config.pill.color)
            case .typing:
                let answer = screen.ask(
                    "Typing speed", "How many words a minute do you type?",
                    note: "Used to estimate the time you save.", current: "\(config.stats.typingWPM)",
                    problem: { (Int($0) ?? 0) > 0 ? nil : "Enter a number above 0." })
                config.stats.typingWPM = Int(answer) ?? config.stats.typingWPM
            }
        }
        return config
    }

    private func pick<Value: Equatable>(
        _ title: String, _ question: String, _ options: [(Value, String)], current: Value, note: String? = nil
    ) -> Value {
        let at = options.firstIndex { $0.0 == current } ?? 0
        return options[screen.pick(title, question, note: note, options: options.map(\.1), current: at)].0
    }

    /// Waits for each permission in turn, offering System Settings while it is missing.
    private func permissions() {
        for permission in Permission.allCases {
            let name = permission.rawValue
            let granted = mac.granted
            var seconds = 3.0
            // macOS asks by itself when Yappa starts, so this is often answered already.
            while !screen.wait(
                "Waiting for the \(name) permission", done: "\(name) permission granted", seconds: seconds,
                until: { granted(permission) })
            {
                let next = screen.pick(
                    name, "Yappa does not have the \(name) permission yet.",
                    note: "Allow Yappa when macOS asks, or switch it on in System Settings.",
                    options: ["Open System Settings", "Check again", "Skip for now"], current: 0)
                if next == 2 { break }
                if next == 0 { mac.openSettings(permission) }
                seconds = 60
            }
        }
    }

    /// Keeps, presses or names the shortcut, then has it pressed to test it.
    private func shortcut(_ config: Config) -> Config {
        enum How { case keep, press, type }
        while true {
            var choices: [(How, String)] = [(.keep, "Keep \(config.shortcut.key)")]
            if mac.canReadKeys { choices.append((.press, "Press a new one")) }
            choices.append((.type, "Type its name, such as right_option or control+space"))
            let how = pick(
                "Shortcut", "Which shortcut starts dictation?", choices, current: .keep,
                note: mac.canReadKeys
                    ? nil
                    : "To press it here, give your terminal the Accessibility permission in System Settings.")
            var next = config
            let combo: KeyCombo
            switch how {
            case .keep:
                // A name the config accepts is a shortcut.
                guard let current = try? KeyCombo(config.shortcut.key) else { return config }
                combo = current
            case .press:
                screen.tell("Press the new shortcut now. Esc goes back.")
                guard let captured = mac.capture() else { continue }
                combo = captured
            case .type:
                let text = screen.ask(
                    "Shortcut", "Type the keys", note: nil, current: config.shortcut.key,
                    problem: { text in
                        do {
                            _ = try KeyCombo(text)
                            return nil
                        } catch {
                            return "\(error)"
                        }
                    })
                guard let typed = try? KeyCombo(text) else { continue }
                combo = typed
            }
            if how != .keep {
                next.shortcut.key = combo.text
                do {
                    _ = try Config(yaml: next.yaml())
                } catch {
                    screen.warn("\(error)")
                    continue
                }
            }
            if combo.isModifierKey {
                next.shortcut.pressTwice = screen.confirm(
                    "Press twice", "Start only when \(combo.text) is pressed twice?",
                    note: "For a key that other apps use too. A single press stops.",
                    current: config.shortcut.pressTwice)
            }
            if test(combo, twice: next.shortcut.startsOnSecondPress) { return next }
        }
    }

    /// Whether to use this shortcut: it was pressed, and nothing else was seen to react.
    private func test(_ combo: KeyCombo, twice: Bool) -> Bool {
        let taken = mac.taken(combo)
        if taken { screen.warn("macOS already uses \(combo.text).") }
        if mac.canReadKeys {
            let name = twice ? "\(combo.text) twice" : combo.text
            screen.tell("Test it: press \(name) now. Esc skips the test.")
            guard mac.pressed(combo, twice) else { return true }
            screen.tell("Yappa saw \(name).")
        }
        return !screen.confirm("Clash", "Did another app react to it?", note: nil, current: taken)
    }
}
