import ArgumentParser
import Foundation
import YapperCore

struct Yapper: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "yapper",
        abstract: "Local-first dictation for macOS.",
        version: Version.current,
        subcommands: [
            Setup.self, Start.self, Stop.self, Status.self, Doctor.self, Uninstall.self,
            Shortcut.self, Words.self, History.self, Stats.self, About.self,
        ]
    )

    /// Help, with the sign-off when it is shown in a terminal.
    static func help(for command: ParsableCommand.Type, terminal: Bool) -> String {
        SignOff.appended(to: Yapper.helpMessage(for: command), terminal: terminal)
    }
}

/// A command that is listed but not built yet.
protocol PlannedCommand: ParsableCommand {}

extension PlannedCommand {
    func run() throws {
        FileHandle.standardError.write(Data("This command is not available yet.\n".utf8))
        throw ExitCode.failure
    }
}

private func describe(_ abstract: String) -> CommandConfiguration {
    CommandConfiguration(abstract: abstract)
}

struct Setup: PlannedCommand { static let configuration = describe("Set up Yapper.") }
struct Start: PlannedCommand { static let configuration = describe("Start the background service.") }
struct Stop: PlannedCommand { static let configuration = describe("Stop the background service.") }
struct Status: PlannedCommand { static let configuration = describe("Show whether Yapper is running.") }
struct Doctor: PlannedCommand {
    static let configuration = describe("Check permissions, models and shortcuts.")
}
struct Uninstall: PlannedCommand { static let configuration = describe("Remove Yapper from login items.") }
struct Shortcut: PlannedCommand { static let configuration = describe("Change the dictation shortcut.") }
struct Words: PlannedCommand { static let configuration = describe("Manage the name dictionary.") }
struct History: PlannedCommand { static let configuration = describe("Show past transcripts.") }
struct Stats: PlannedCommand { static let configuration = describe("Show usage statistics.") }
struct About: PlannedCommand { static let configuration = describe("Show version and license.") }
