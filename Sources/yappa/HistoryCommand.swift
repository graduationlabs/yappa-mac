import ArgumentParser
import Foundation
import YappaCore

struct History: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Manage encrypted dictation history.",
        subcommands: [Export.self, Clear.self]
    )

    func run() throws {
        let config = (try? Config.load()) ?? Config()
        let store = HistoryStore()
        print("History: \(config.history.enabled ? "enabled" : "disabled")")
        if config.history.keepDays > 0 {
            print("Retention: \(config.history.keepDays) days")
        }
        print("Stored: \(store.hasEntries ? "yes" : "none")")
    }

    struct Export: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Export decrypted history as JSON (requires Touch ID or password)."
        )

        @Option(name: .shortAndLong, help: "Write JSON to a file instead of stdout.")
        var output: String?

        func run() throws {
            guard DeviceAuth.authenticateSync(reason: "Export encrypted dictation history") else {
                throw ValidationError("Authentication failed.")
            }
            let config = (try? Config.load()) ?? Config()
            let data = try HistoryStore().exportJSON(retentionDays: config.history.keepDays)
            if let output {
                let url = URL(fileURLWithPath: output)
                try data.write(to: url, options: .atomic)
                print("Exported history to \(url.path)")
            } else if let text = String(data: data, encoding: .utf8) {
                print(text)
            }
        }
    }

    struct Clear: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Delete encrypted history (requires Touch ID or password)."
        )

        func run() throws {
            guard DeviceAuth.authenticateSync(reason: "Delete encrypted dictation history") else {
                throw ValidationError("Authentication failed.")
            }
            try HistoryStore().clear()
            print("History deleted.")
        }
    }
}
