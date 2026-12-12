import AVFoundation
import ApplicationServices
import ArgumentParser
import Foundation
import YapperCore

/// The service itself, started by launchd. There is no recording yet: the shortcut's actions are logged.
struct Run: ParsableCommand {
    static let configuration = CommandConfiguration(shouldDisplay: false)

    func run() throws {
        let config: Config
        do {
            config = try Config.load()
        } catch {
            // Exit cleanly, so that launchd does not restart into the same mistake.
            log("\(error)")
            return
        }
        var router = try KeyRouter(config: config)
        var tap: KeyTap?
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 cannot read safely.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)

        let service = Service()
        if !AXIsProcessTrusted() {
            log(
                "waiting for Accessibility: System Settings, Privacy & Security, Accessibility. "
                    + "If yapper is already switched on there, remove it with − and run `yapper start` again."
            )
        }
        while true {
            if tap == nil, AXIsProcessTrusted() {
                tap = KeyTap { input in
                    let result = router.handle(input, at: ProcessInfo.processInfo.systemUptime)
                    if let action = result.action { log("\(action)") }
                    return result.swallow
                }
                if tap != nil { log("listening for \(config.shortcut.key)") }
            }
            try service.write(
                ServiceReport(
                    pid: getpid(),
                    microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                    accessibility: AXIsProcessTrusted()))
            // Runs the run loop, which delivers key presses.
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 2))
        }
    }

    /// Goes to the service log.
    private func log(_ message: String) {
        FileHandle.standardError.write(Data("\(Date.now.formatted(.iso8601)) \(message)\n".utf8))
    }
}
