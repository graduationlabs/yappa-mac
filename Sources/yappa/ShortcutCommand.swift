import ArgumentParser
import Foundation
import YappaCore

struct Shortcut: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Change the dictation shortcut.")

    @Argument(help: "For example right_option, control+space or f13. Leave out to press the keys instead.")
    var keys: String?

    @Flag(
        inversion: .prefixedNo,
        help: "Start only when the key is pressed twice. For a modifier key on its own.")
    var twice: Bool?

    @Flag(help: "Use it even if macOS already uses it.")
    var force = false

    func run() throws {
        let combo = try keys.map { try KeyCombo($0) } ?? pressed()
        if systemShortcuts().contains(combo), !force {
            let use = combo.familiarUse.map { " for \($0)" } ?? ""
            print("macOS already uses \(combo.text)\(use). Use it anyway? [y/N] ", terminator: "")
            guard readLine()?.lowercased() == "y" else { throw ExitCode.failure }
        }
        var config = try Config.load()
        config.shortcut.key = combo.text
        if let twice { config.shortcut.pressTwice = twice }
        if twice == true && !combo.isModifierKey {
            throw ValidationError(
                "Only a modifier key on its own, such as right_control, can be pressed twice.")
        }
        // Never save a config that the service would refuse to start with.
        _ = try Config(yaml: config.yaml())
        try config.save()

        // Restart a running service, so that the old shortcut stops working at once.
        let service = Service()
        if try service.state() != .stopped, let executable = Bundle.main.executableURL {
            try service.start(
                executable: executable.resolvingSymlinksInPath().path, atLogin: config.app.startAtLogin)
        }
        let often = config.shortcut.startsOnSecondPress ? ", pressed twice" : ""
        let text = "The dictation shortcut is now \(combo.text)\(often)."
        print(SignOff.appended(to: text, terminal: isatty(STDOUT_FILENO) == 1))
    }

    /// Waits for the user to press a key or combination.
    private func pressed() throws -> KeyCombo {
        var capture = KeyCapture()
        var outcome = KeyCapture.Outcome.waiting
        let tap = KeyTap { input in
            guard outcome == .waiting else { return false }
            let result = capture.handle(input)
            outcome = result.outcome
            return result.swallow
        }
        guard tap != nil else {
            throw ValidationError(
                "Your terminal needs the Accessibility permission to read key presses. "
                    + "Or name the keys: yappa shortcut control+space")
        }
        print("Press the new shortcut (Escape cancels)…")
        while outcome == .waiting { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        guard case .captured(let combo) = outcome else { throw ExitCode.failure }
        // Checks that it is a shortcut that can be used.
        return try KeyCombo(combo.text)
    }
}
