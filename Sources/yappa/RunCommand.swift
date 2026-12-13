import AVFoundation
import AppKit
import ApplicationServices
import ArgumentParser
import Foundation
import YappaCore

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
        // No Dock icon and no menu: the pill is all there is to see.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let speaker = Speaker()
        let pill = PillPanel(
            position: config.pill.position, palette: config.pill.color, cursorWidth: config.pill.cursorWidth)
        let stats = config.stats.enabled ? StatsStore() : nil
        let record: @MainActor (StatsEntry) -> Void = { entry in
            do {
                try stats?.record(entry)
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
            }
        }
        let dictation = try Dictation(
            config: config, pill: pill, cleanupModel: AppleCleanup(), record: record,
            play: { speaker.play($0) })
        Task { await pill.rehearse() }
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 cannot read safely.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await dictation.loadModels()
        }

        let service = Service()
        if !AXIsProcessTrusted() {
            dictation.log(
                "waiting for Accessibility: System Settings, Privacy & Security, Accessibility. "
                    + "If yappa is already switched on there, remove it with − and run `yappa start` again."
            )
        }
        Task {
            var tap: KeyTap?
            while true {
                if tap == nil, AXIsProcessTrusted() {
                    tap = KeyTap { input in MainActor.assumeIsolated { dictation.handle(input) } }
                    if tap != nil { dictation.log("listening for \(config.shortcut.key)") }
                }
                do {
                    try service.write(
                        ServiceReport(
                            pid: getpid(),
                            microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                            accessibility: AXIsProcessTrusted()))
                } catch {
                    dictation.log("could not write the status: \(error)")
                }
                try? await Task.sleep(for: .seconds(2))
            }
        }
        // Delivers the key presses and draws the pill.
        app.run()
    }
}
