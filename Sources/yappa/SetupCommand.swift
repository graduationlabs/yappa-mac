import AVFoundation
import AppKit
import ArgumentParser
import Foundation
import Noora
import YappaCore

struct Setup: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Set up Yappa.",
        subcommands: [
            Shortcuts.self, Speech.self, Cleanup.self, Review.self, Position.self, Colors.self, Typing.self,
        ])

    func run() throws {
        try Self.needsTerminal()
        guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path else {
            throw ServiceError(description: "Cannot find the yappa program.")
        }
        let screen = NooraScreen()
        screen.welcome()
        // Running first, so that macOS asks for the permissions on Yappa's behalf.
        let service = Service()
        if case .stopped = try service.state() {
            try service.start(executable: executable, atLogin: try Config.load().app.startAtLogin)
        }
        let config = try Self.ask(SetupFlow.Part.allCases, on: screen)
        if !Doctor.isDownloaded(config.speech.model) || !SpeechDetector.isDownloaded {
            let size = config.speech.model == .parakeet ? " (about 615 MB)" : ""
            if screen.confirm(
                "Download", "Download the speech model now\(size)?",
                note: "With the small model that hears silence.", current: false)
            {
                let model = config.speech.model
                Self.download("the speech model", on: screen) {
                    if !SpeechDetector.isDownloaded { try await SpeechDetector.download() }
                    try await makeSpeechEngine(model).download()
                }
            }
        }
        let cleanup = S1MiniCleanup.installed(log: { _ in })
        if config.cleanup.enabled, config.cleanup.model == .s1Mini, cleanup.unavailable != nil,
            screen.confirm(
                "Download", "Download S1-mini by Superwhisper now (645 MB)?", note: nil, current: false)
        {
            Self.download("S1-mini", on: screen) { try await cleanup.download() }
        }
        // Started again, so that it loads what is now there.
        try service.start(executable: executable, atLogin: config.app.startAtLogin)
        screen.finished(config)
    }

    private static func download(
        _ name: String, on screen: NooraScreen, _ work: @escaping @Sendable () async throws -> Void
    ) {
        let done = DispatchSemaphore(value: 0)
        nonisolated(unsafe) var failure: (any Error)?
        Task.detached {
            do { try await work() } catch { failure = error }
            done.signal()
        }
        _ = screen.wait(
            "Downloading \(name)", done: "Download finished", seconds: 3600,
            until: { done.wait(timeout: .now()) == .success })
        if let failure { screen.warn("Could not download \(name): \(failure)") }
    }

    private static func needsTerminal() throws {
        guard isatty(STDIN_FILENO) == 1, isatty(STDOUT_FILENO) == 1 else {
            throw ValidationError("`yappa setup` asks questions, so it needs a terminal.")
        }
    }

    /// Asks, and saves only once every question is answered: leaving early exits before that. A running Yappa
    /// reads the file by itself.
    @discardableResult
    static func ask(_ parts: [SetupFlow.Part], on screen: NooraScreen = NooraScreen()) throws -> Config {
        try needsTerminal()
        let config = SetupFlow(screen, mac: mac()).run(parts, on: try Config.load())
        try config.save()
        return config
    }

    private static func mac() -> SetupFlow.Mac {
        SetupFlow.Mac(
            granted: { permission in
                // The permissions are the running service's, not this terminal's.
                guard case .running(_, let report?) = try? Service().state() else { return false }
                return permission == .microphone ? report.microphone : report.accessibility
            },
            openSettings: { permission in
                let pane = permission == .microphone ? "Privacy_Microphone" : "Privacy_Accessibility"
                let link = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
                if let url = URL(string: link) { NSWorkspace.shared.open(url) }
            },
            canReadKeys: KeyTap { _ in false } != nil,
            capture: {
                var capture = KeyCapture()
                var outcome = KeyCapture.Outcome.waiting
                readKeys(until: { outcome != .waiting }) { input in
                    let result = capture.handle(input)
                    outcome = result.outcome
                    return result.swallow
                }
                guard case .captured(let combo) = outcome else { return nil }
                return combo
            },
            pressed: { wanted, twice in
                // Stopped for the test, so that pressing the shortcut does not start a dictation.
                let service = Service()
                let wasRunning = (try? service.stop()) == true
                defer {
                    if wasRunning, let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path
                    {
                        try? service.start(
                            executable: executable,
                            atLogin: (try? Config.load())?.app.startAtLogin ?? true)
                    }
                }
                var capture = KeyCapture()
                var seen: Bool?
                var double = DoublePress()
                readKeys(until: { seen != nil }) { input in
                    let time = input.time ?? ProcessInfo.processInfo.systemUptime
                    if twice, double.handle(input, key: wanted.code, at: time) { seen = true }
                    switch capture.handle(input).outcome {
                    case .captured(let combo) where combo == wanted && !twice: seen = true
                    case .cancelled: seen = false
                    case .captured: capture = KeyCapture()
                    case .waiting: break
                    }
                    // Let through, so that whatever else uses these keys shows itself.
                    return false
                }
                return seen == true
            },
            taken: { systemShortcuts().contains($0) })
    }

    /// Hands every key to `handle`, which says whether to hide it, until `finished`.
    private static func readKeys(until finished: () -> Bool, handle: @escaping (KeyInput) -> Bool) {
        let tap = KeyTap(handler: handle)
        while tap != nil, !finished() { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)) }
        // Lets the keys come back up, then drops whatever reached the terminal.
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.3))
        tcflush(STDIN_FILENO, TCIFLUSH)
        withExtendedLifetime(tap) {}
    }

    private static func section(_ name: String, _ abstract: String) -> CommandConfiguration {
        CommandConfiguration(commandName: name, abstract: abstract)
    }

    struct Shortcuts: ParsableCommand {
        static let configuration = section("shortcut", "Shortcut and recording mode.")
        func run() throws { try Setup.ask([.shortcut, .mode]) }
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
