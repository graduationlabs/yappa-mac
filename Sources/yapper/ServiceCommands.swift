import AVFoundation
import ApplicationServices
import ArgumentParser
import Foundation
import YapperCore

/// Prints information, with the sign-off in a terminal.
private func show(_ text: String) {
    print(SignOff.appended(to: text, terminal: isatty(STDOUT_FILENO) == 1))
}

struct Start: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Start the background service.")

    func run() throws {
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path else {
            throw ServiceError(description: "Cannot find the yapper program.")
        }
        _ = try Config.load()  // a mistake in the config is reported here, not only in the log
        try Service().start(executable: executable)
        show("Yapper started. It will also start when you log in.")
    }
}

struct Stop: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Stop the background service.")

    func run() throws {
        show(try Service().stop() ? "Yapper stopped until you next log in." : "Yapper is not running.")
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show whether Yapper is running.")

    func run() throws {
        let service = Service()
        show(service.describe(try service.state()))
    }
}

struct Disable: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Stop Yapper and do not start it at login.")

    func run() throws {
        try Service().disable()
        show("Yapper is stopped and will not start at login. `yapper start` turns it back on.")
    }
}
