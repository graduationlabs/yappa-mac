import AVFoundation
import ApplicationServices
import ArgumentParser
import Foundation
import YapperCore

/// The service itself, started by launchd.
struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(shouldDisplay: false)

    func run() throws {
        // `run` is called on the main thread, whose run loop delivers key presses.
        try MainActor.assumeIsolated { try serve() }
    }

    @MainActor
    private func serve() throws {
        let config: Config
        do {
            config = try Config.load()
        } catch {
            // Exit cleanly, so that launchd does not restart into the same mistake.
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            return
        }
        let dictation = try Dictation(config: config)
        var tap: KeyTap?
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 cannot read safely.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await dictation.loadDetector()
        }

        let service = Service()
        if !AXIsProcessTrusted() {
            dictation.log(
                "waiting for Accessibility: System Settings, Privacy & Security, Accessibility. "
                    + "If yapper is already switched on there, remove it with − and run `yapper start` again."
            )
        }
        while true {
            if tap == nil, AXIsProcessTrusted() {
                tap = KeyTap { input in MainActor.assumeIsolated { dictation.handle(input) } }
                if tap != nil { dictation.log("listening for \(config.shortcut.key)") }
            }
            try service.write(
                ServiceReport(
                    pid: getpid(),
                    microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                    accessibility: AXIsProcessTrusted()))
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        }
    }
}
