import ArgumentParser
import Foundation
import YappaCore

struct Stats: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Show usage statistics.", subcommands: [Clear.self])

    @Flag(help: "Everything recorded, not only the last 30 days.")
    var all = false

    func run() throws {
        let config = try Config.load()
        let terminal = isatty(STDOUT_FILENO) == 1
        // Today and the 29 days before it.
        let first = Calendar.current.date(byAdding: .day, value: -29, to: .now)!
        let report = StatsReport(
            rows: try StatsStore().rows(since: all ? nil : StatsStore.day(first)),
            typingWPM: config.stats.typingWPM)
        var text = report.text(title: all ? "Yappa stats" : "Yappa stats, last 30 days", color: terminal)
        if !config.stats.enabled { text += "\n\nStats are off, so nothing new is recorded." }
        print(SignOff.appended(to: text, terminal: terminal))
    }

    struct Clear: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Delete all statistics.")

        func run() throws {
            try StatsStore().clear()
            print(SignOff.appended(to: "Statistics deleted.", terminal: isatty(STDOUT_FILENO) == 1))
        }
    }
}
