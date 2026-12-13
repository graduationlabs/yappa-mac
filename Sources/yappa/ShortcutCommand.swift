import ArgumentParser
import Foundation
import YappaCore

struct Shortcut: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Change the dictation shortcut.")

    @Argument(help: "For example right_option, control+space or f13. Leave out to press the keys instead.")
    var keys: String?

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
        // Never save a config that the service would refuse to start with.
        _ = try Config(yaml: config.yaml())
        try config.save()

        // Restart a running service, so that the old shortcut stops working at once.
        let service = Service()
        if try service.state() != .stopped, let executable = Bundle.main.executableURL {
            try service.start(executable: executable.resolvingSymlinksInPath().path)
        }
        let text = "The dictation shortcut is now \(combo.text)."
        print(SignOff.appended(to: text, terminal: isatty(STDOUT_FILENO) == 1))
    }

    /// Waits for the user to press a key or combination.
    private func pressed() throws -> KeyCombo {
        var found: KeyCombo?
        var held: Int?
        let tap = KeyTap { input in
            switch input.kind {
            case .down:
                held = nil
                found = KeyCombo(modifiers: input.modifiers, code: input.code)
            case .modifiersChanged:
                // A modifier counts when it is released with nothing else pressed.
                if input.pressed {
                    held = input.code
                } else if held == input.code, found == nil {
                    found = KeyCombo(code: input.code)
                }
            case .up:
                return false
            }
            return true
        }
        guard tap != nil else {
            throw ValidationError(
                "Your terminal needs the Accessibility permission to read key presses. "
                    + "Or name the keys: yappa shortcut control+space")
        }
        print("Press the new shortcut (Escape cancels)…")
        while found == nil { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        guard let combo = found, combo.code != 53 else { throw ExitCode.failure }
        // Checks that it is a shortcut that can be used.
        return try KeyCombo(combo.text)
    }
}
