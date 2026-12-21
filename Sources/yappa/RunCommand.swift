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
        // No Dock icon: the menu bar and the pill are all there is to see.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.appearance = NSAppearance(named: .darkAqua)
        let speaker = Speaker()
        let pill = PillPanel(
            position: config.pill.position, palette: config.pill.color,
            glassOpacity: config.pill.glassOpacity, shortcut: config.shortcut)
        let stats = config.stats.enabled ? StatsStore() : nil
        let record: @MainActor (StatsEntry) -> Void = { entry in
            do {
                try stats?.record(entry)
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
            }
        }
        let historyStore = HistoryStore()
        let recordHistory: @MainActor (HistoryEntry, Int) -> Void = { entry, keepDays in
            do {
                try historyStore.append(entry, retentionDays: keepDays)
            } catch {
                FileHandle.standardError.write(Data("\(error)\n".utf8))
            }
        }
        let menu = MenuModel(config: config)
        // One of each, so that switching back and forth does not load or download twice.
        let s1Mini = S1MiniCleanup.installed(
            log: { message in
                FileHandle.standardError.write(Data("\(Date.now.formatted(.iso8601)) \(message)\n".utf8))
            }, status: Dictation.onMain { menu.cleanupStatus = $0 })
        let dictation = try Dictation(
            config: config, pill: pill,
            cleanupModels: { model in
                switch model {
                case .apple: AppleCleanup()
                case .s1Mini: s1Mini
                }
            }, speechStatus: { menu.speechStatus = $0 },
            offerDownload: { menu.showSettings() }, record: record, recordHistory: recordHistory,
            names: {
                do {
                    return try NameDictionary.load()
                } catch {
                    FileHandle.standardError.write(Data("the name dictionary could not be read\n".utf8))
                    return NameDictionary()
                }
            }, remember: rememberFocus, learner: Learner(),
            play: { speaker.play($0) })
        Task { await pill.rehearse() }
        var startsAtLogin = config.app.startAtLogin
        menu.onChange = { config in
            dictation.apply(config)
            guard config.app.startAtLogin != startsAtLogin,
                let executable = Bundle.main.executableURL?.resolvingSymlinksInPath().path
            else { return }
            startsAtLogin = config.app.startAtLogin
            do {
                try Service().setStartsAtLogin(startsAtLogin, executable: executable)
            } catch {
                dictation.log("could not change start at login: \(error)")
            }
        }
        menu.pasteLast = { dictation.pasteLast() }
        menu.downloadSpeech = { dictation.downloadSpeech() }
        menu.downloadCleanup = { dictation.downloadCleanup() }
        if s1Mini.unavailable != nil { menu.cleanupStatus = .needed }
        menu.playWelcome = { if menu.config.sounds { speaker.play(.welcome) } }
        MenuModel.shared = menu
        // The literal value of kAXTrustedCheckOptionPrompt, which Swift 6 cannot read safely.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        Task {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
            await dictation.loadModels()
            menu.loaded = true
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
                    tap = KeyTap { input in
                        MainActor.assumeIsolated {
                            // Keys pressed elsewhere are not meant for a shortcut being recorded.
                            if !NSApp.isActive { menu.stopRecording() }
                            return menu.record(input) ?? dictation.handle(input)
                        }
                    }
                    if tap != nil {
                        let shortcut = menu.config.shortcut
                        let twice = shortcut.startsOnSecondPress ? ", pressed twice" : ""
                        dictation.log("listening for \(shortcut.key)\(twice)")
                    }
                }
                menu.listening = tap != nil
                menu.microphone = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
                menu.accessibility = AXIsProcessTrusted()
                // So that editing the file by hand works like using the menu.
                menu.reload()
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
        // Delivers the key presses and draws the menu and the pill.
        MenuApp.main()
    }
}
