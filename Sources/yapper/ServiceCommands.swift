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

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Remove Yapper from login items.")

    func run() throws {
        try Service().uninstall()
        show("Yapper is stopped and will not start at login. Your config is kept.")
    }
}

/// The service itself, started by launchd. It only reports its permissions so far.
struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(shouldDisplay: false)

    func run() throws {
        let service = Service()
        while true {
            try service.write(
                ServiceReport(
                    pid: getpid(),
                    microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                    accessibility: AXIsProcessTrusted()))
            // Runs the run loop, so that permission changes are picked up.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        }
    }
}
