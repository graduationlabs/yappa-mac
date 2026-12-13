import ArgumentParser
import Foundation
import YappaCore

struct Setup: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Set up Yappa.",
        subcommands: [
            Shortcuts.self, Speech.self, Cleanup.self, Review.self, Position.self, Colors.self, Typing.self,
        ])

    func run() throws {
        show(
            "Yappa asks for the microphone and Accessibility permissions when it starts. "
                + "Return keeps the answer shown.")
        let config = try Self.ask(SetupFlow.Part.allCases)
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path else {
            throw ServiceError(description: "Cannot find the yappa program.")
        }
        try Service().start(executable: executable, atLogin: config.app.startAtLogin)
        show("\nYappa is set up and running. It lives in the menu bar.")
    }

    /// Asks, and saves only once every question is answered. A running Yappa reads the file by itself.
    @discardableResult
    static func ask(_ parts: [SetupFlow.Part]) throws -> Config {
        let terminal = isatty(STDOUT_FILENO) == 1
        let flow = SetupFlow(
            read: { readLine() }, write: { print($0) },
            swatch: { palette in
                guard terminal else { return "" }
                let hex = palette.gradient.1
                return "\u{1B}[38;2;\(hex >> 16 & 0xFF);\(hex >> 8 & 0xFF);\(hex & 0xFF)m●●\u{1B}[0m "
            },
            taken: { systemShortcuts().contains($0) })
        do {
            let config = try flow.run(parts, on: Config.load())
            try config.save()
            return config
        } catch is SetupFlow.Ended {
            throw ValidationError("Setup was stopped before the end, so nothing was changed.")
        }
    }

    private static func section(_ name: String, _ abstract: String) -> CommandConfiguration {
        CommandConfiguration(commandName: name, abstract: abstract)
    }

    struct Shortcuts: ParsableCommand {
        static let configuration = section("shortcut", "Shortcut and recording mode.")
        func run() throws { try Setup.ask([.shortcut]) }
    }

    struct Speech: ParsableCommand {
        static let configuration = section("speech", "Speech model.")
        func run() throws { try Setup.ask([.speech]) }
    }

    struct Cleanup: ParsableCommand {
        static let configuration = section("cleanup", "Cleanup on or off.")
        func run() throws { try Setup.ask([.cleanup]) }
    }

    struct Review: ParsableCommand {
        static let configuration = section("review", "Review on or off.")
        func run() throws { try Setup.ask([.review]) }
    }

    struct Position: ParsableCommand {
        static let configuration = section("position", "Where the pill opens.")
        func run() throws { try Setup.ask([.position]) }
    }

    struct Colors: ParsableCommand {
        static let configuration = section("colors", "The pill's color.")
        func run() throws { try Setup.ask([.colors]) }
    }

    struct Typing: ParsableCommand {
        static let configuration = section("typing", "Your typing speed.")
        func run() throws { try Setup.ask([.typing]) }
    }
}
