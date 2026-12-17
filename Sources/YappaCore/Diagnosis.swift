/// The checks behind `yappa doctor`. They only look at what they are given.
public struct Diagnosis: Equatable, Sendable {
    public struct Check: Equatable, Sendable {
        public var text: String
        /// What to do about it. Nil when the check passed.
        public var fix: String?

        public init(_ text: String, fix: String? = nil) {
            self.text = text
            self.fix = fix
        }
    }

    public var checks: [Check]

    public var hasProblems: Bool { checks.contains { $0.fix != nil } }

    public var report: String {
        checks.map { check in
            check.fix.map { "✗ \(check.text)\n  Fix: \($0)" } ?? "✓ \(check.text)"
        }.joined(separator: "\n")
    }

    /// `service` is nil when launchd could not be asked.
    public init(
        config: Result<Config, any Error>,
        configPath: String,
        service: Service.State?,
        logPath: String,
        systemShortcuts: [KeyCombo],
        speechModelDownloaded: (Config.Speech.Model) -> Bool,
        detectorDownloaded: () -> Bool
    ) {
        var loaded: Config?
        switch config {
        case .success(let value):
            loaded = value
            checks = [Check("The config loads")]
        case .failure(let error):
            checks = [
                Check(
                    "The config does not load: \(error)",
                    fix: "Correct \(configPath), or delete it to use the defaults.")
            ]
        }
        checks += Self.service(service, logPath: logPath)

        let download = "Download it in Settings or run `yappa setup`. If that fails, see \(logPath)."
        checks.append(
            detectorDownloaded()
                ? Check("The speech detection model is downloaded")
                : Check("The speech detection model is not downloaded", fix: download))

        // The rest depends on what the config says.
        guard let loaded else { return }
        let model = loaded.speech.model
        checks.append(
            speechModelDownloaded(model)
                ? Check("The \(model.rawValue) speech model is downloaded")
                : Check("The \(model.rawValue) speech model is not downloaded", fix: download))
        checks.append(
            Self.shortcut(
                "dictation", loaded.shortcut.key, systemShortcuts,
                fix: "Choose another with `yappa shortcut`, or turn the macOS one off in System Settings, "
                    + "Keyboard, Keyboard Shortcuts."))
        checks.append(
            Self.shortcut(
                "paste-last", loaded.shortcut.pasteLastKey, systemShortcuts,
                fix: "Change `shortcut.paste_last_key` in \(configPath) and run `yappa start`, or turn the "
                    + "macOS one off in System Settings, Keyboard, Keyboard Shortcuts."))
        checks.append(
            Self.shortcut(
                "add-word", loaded.shortcut.addWordKey, systemShortcuts,
                fix: "Change `shortcut.add_word_key` in \(configPath) and run `yappa start`, or turn the "
                    + "macOS one off in System Settings, Keyboard, Keyboard Shortcuts."))
    }

    /// The permissions are the running service's: asked from a terminal, macOS answers for the terminal.
    private static func service(_ state: Service.State?, logPath: String) -> [Check] {
        let unchecked = "Microphone and Accessibility permissions could not be checked"
        let afterStart = "Start Yappa, then run `yappa doctor` again."
        switch state {
        case nil:
            return [
                Check("Cannot tell whether Yappa is running", fix: "See \(logPath)."),
                Check(unchecked, fix: afterStart),
            ]
        case .stopped:
            return [
                Check("Yappa is not running", fix: "Run `yappa start`."),
                Check(unchecked, fix: afterStart),
            ]
        case .notResponding:
            return [
                Check("Yappa is loaded but not running", fix: "See \(logPath), then run `yappa start`."),
                Check(unchecked, fix: afterStart),
            ]
        case .running(_, nil):
            return [
                Check("Yappa is running"),
                Check(unchecked, fix: "Wait a few seconds, then run `yappa doctor` again."),
            ]
        case .running(_, let report?):
            return [
                Check("Yappa is running"),
                permission("Microphone", granted: report.microphone),
                permission("Accessibility", granted: report.accessibility),
            ]
        }
    }

    private static func permission(_ name: String, granted: Bool) -> Check {
        guard !granted else { return Check("\(name) permission is granted") }
        return Check(
            "\(name) permission is missing",
            fix: "Switch yappa on in System Settings, Privacy & Security, \(name), then run `yappa start`. "
                + "If it is already on, remove it with − first.")
    }

    private static func shortcut(
        _ name: String, _ text: String, _ system: [KeyCombo], fix: String
    ) -> Check {
        // A loaded config holds only shortcuts that can be read.
        guard let combo = try? KeyCombo(text), system.contains(combo) else {
            return Check("The \(name) shortcut \(text) is not used by macOS")
        }
        let use = combo.familiarUse.map { " for \($0)" } ?? ""
        return Check("macOS already uses the \(name) shortcut \(text)\(use)", fix: fix)
    }
}
