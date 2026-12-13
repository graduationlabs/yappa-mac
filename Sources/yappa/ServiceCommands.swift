import AVFoundation
import ApplicationServices
import ArgumentParser
import Foundation
import YappaCore

/// Prints information, with the sign-off in a terminal.
func show(_ text: String) {
    print(SignOff.appended(to: text, terminal: isatty(STDOUT_FILENO) == 1))
}

struct Start: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Start the background service.")

    func run() throws {
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path else {
            throw ServiceError(description: "Cannot find the yappa program.")
        }
        let config = try Config.load()  // a mistake in the config is reported here, not only in the log
        try Service().start(executable: executable, atLogin: config.app.startAtLogin)
        let login =
            config.app.startAtLogin ? " It will also start when you log in." : " Start at login is off."
        show("Yappa started.\(login)\n" + Numbers.notice(enabled: config.numbers))
    }
}

struct Stop: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Stop the background service.")

    func run() throws {
        show(try Service().stop() ? "Yappa stopped until you next log in." : "Yappa is not running.")
    }
}

struct Status: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show whether Yappa is running.")

    func run() throws {
        let service = Service()
        var text = service.describe(try service.state())
        // A mistake in the config is for `yappa start` to report; the status is still worth showing.
        if let config = try? Config.load() { text += "\n" + Numbers.notice(enabled: config.numbers) }
        show(text)
    }
}

struct Disable: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Stop Yappa and do not start it at login.")

    func run() throws {
        try Service().disable()
        show("Yappa is stopped and will not start at login. `yappa start` turns it back on.")
    }
}
