import AppKit
import Observation
import SwiftUI
import YappaCore

/// What the menu shows, and what settings change. The config file stays the source of truth.
@Observable @MainActor
final class MenuModel {
    static var shared: MenuModel?

    private(set) var config: Config
    /// Whether the file cannot be read, in which case the menu must not overwrite it.
    private(set) var broken = false
    var listening = false
    var microphone = false
    var accessibility = false
    /// Why the last change was not saved.
    private(set) var problem: String?
    /// The shortcut waiting for keys to be pressed.
    private(set) var recording: WritableKeyPath<Config, String>?
    @ObservationIgnored private var capture = KeyCapture()
    var loaded = false
    var speechStatus: ModelStatus?
    var cleanupStatus: ModelStatus?
    @ObservationIgnored var downloadSpeech: () -> Void = {}
    @ObservationIgnored var downloadCleanup: () -> Void = {}
    @ObservationIgnored var showSettings: () -> Void = {}

    /// Apple's model is macOS's to size.
    var speechSize: String { config.speech.model == .parakeet ? "about 615 MB" : "" }
    @ObservationIgnored var onChange: (Config) -> Void = { _ in }
    @ObservationIgnored var pasteLast: () -> Void = {}
    @ObservationIgnored var playWelcome: () -> Void = {}
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var changed: Date?

    init(config: Config, file: URL = Config.defaultFile) {
        self.config = config
        self.file = file
        changed = Self.modified(file)
    }

    /// Green when ready, yellow on the way there, orange when something needs doing.
    func binding<Value: Equatable>(_ key: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(get: { self.config[keyPath: key] }, set: { self.set(key, to: $0) })
    }

    var indicator: Color {
        if broken || !listening { return .orange }
        return loaded && speechStatus?.isNews != true ? .green : .yellow
    }

    var status: String {
        if broken { return "The config file has a mistake" }
        if !listening { return "Waiting for Accessibility permission" }
        if let speech = speechStatus, speech.isNews { return "Speech model: \(speech.text)" }
        if config.cleanup.enabled, config.cleanup.model == .s1Mini, let cleanup = cleanupStatus,
            cleanup.isNews
        {
            return "S1-mini: \(cleanup.text)"
        }
        return loaded ? "Yappa is ready" : "Loading the speech model…"
    }

    /// Takes on the file if it was edited.
    func reload() {
        let now = Self.modified(file)
        guard now != changed else { return }
        changed = now
        read()
    }

    /// Changes one setting in the file, on top of whatever else was edited there.
    func set<Value: Equatable>(_ key: WritableKeyPath<Config, Value>, to value: Value) {
        read()
        guard !broken, config[keyPath: key] != value else { return }
        var next = config
        next[keyPath: key] = value
        do {
            // Never save a config that Yappa would refuse to load.
            _ = try Config(yaml: next.yaml())
        } catch {
            problem = "\(error)"
            return
        }
        problem = nil
        config = next
        do {
            try config.save(to: file)
            changed = Self.modified(file)
            onChange(config)
        } catch {
            FileHandle.standardError.write(Data("could not save the config: \(error)\n".utf8))
        }
    }

    func startRecording(_ shortcut: WritableKeyPath<Config, String>) {
        capture = KeyCapture()
        problem = nil
        recording = shortcut
    }

    func stopRecording() {
        recording = nil
    }

    /// Takes a key press while a shortcut is being recorded. Nil means the key is for dictation.
    func record(_ input: KeyInput) -> Bool? {
        guard let shortcut = recording else { return nil }
        let result = capture.handle(input)
        if result.outcome != .waiting { recording = nil }
        if case .captured(let combo) = result.outcome { set(shortcut, to: combo.text) }
        return result.swallow
    }

    private func read() {
        do {
            let next = try Config.load(from: file)
            broken = false
            if next != config {
                config = next
                onChange(next)
            }
        } catch {
            broken = true
        }
    }

    private static func modified(_ file: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }
}

/// The menu bar item and its panel, laid out like the system's own, such as Focus.
struct MenuApp: App {
    static let settings = "settings"

    /// The app icon's bubble and waves in one color, which macOS picks to suit the menu bar.
    private static let icon: NSImage? = {
        guard let url = Bundle.main.url(forResource: "menubar", withExtension: "svg"),
            let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 17, height: 17)
        image.accessibilityDescription = "Yappa"
        return image
    }()

    var body: some Scene {
        MenuBarExtra {
            if let model = MenuModel.shared { MenuContent(model: model) }
        } label: {
            MenuIcon(icon: Self.icon)
        }
        .menuBarExtraStyle(.window)
        // A normal window rather than a `Settings` scene, which cannot be resized or maximized.
        Window("Yappa Settings", id: Self.settings) {
            if let model = MenuModel.shared { SettingsView(model: model) }
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 900, height: 640)
        // Opened from the menu only, never at login.
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .appSettings) { SettingsCommand() }
            // Settings has the About section, so macOS's own panel is not offered.
            CommandGroup(replacing: .appInfo) {}
        }
        Window("Welcome to Yappa", id: WalkthroughView.window) {
            if let model = MenuModel.shared { WalkthroughView(model: model) }
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultSize(width: WalkthroughView.size.width, height: WalkthroughView.size.height)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

/// Command-Comma opens the settings window, as in any Mac app.
private struct SettingsCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Settings…") {
            openWindow(id: MenuApp.settings)
            SettingsWindow.bringForward()
        }
        .keyboardShortcut(",")
    }
}

/// The menu bar icon. It is there from the start, so it is what opens the walkthrough at first run.
private struct MenuIcon: View {
    let icon: NSImage?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
            } else {
                // Run from outside the app, which has the icon.
                Image(systemName: "text.bubble").accessibilityLabel("Yappa")
            }
        }
        .task {
            MenuModel.shared?.showSettings = {
                openWindow(id: MenuApp.settings)
                SettingsWindow.bringForward()
            }
            // Only the app has its own settings and window to remember this by.
            guard Bundle.main.bundlePath.hasSuffix(".app"), WalkthroughView.isNeeded() else { return }
            WalkthroughView.markShown()
            openWindow(id: WalkthroughView.window)
            SettingsWindow.bringForward()
        }
    }
}

struct MenuContent: View {
    let model: MenuModel
    var mark = Self.bundledMark
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow

    private static let website = URL(string: "https://graduationlabs.co")!

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            separator
            row("Paste Last Dictation", keys: Self.symbols(for: model.config.shortcut.pasteLastKey)) {
                // Once the panel is gone, so that the text goes to the app underneath.
                Task {
                    try? await Task.sleep(for: .milliseconds(200))
                    model.pasteLast()
                }
            }
            separator
            settings
            separator
            row("Quit", action: quit)
            if let mark {
                separator
                Button {
                    dismiss()
                    NSWorkspace.shared.open(Self.website)
                } label: {
                    Image(nsImage: mark).renderingMode(.template).foregroundStyle(.primary.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("graduationlabs.co")
                .accessibilityLabel("graduationlabs.co")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
        .padding(.vertical, 8)
        .frame(width: 280)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Circle().fill(model.indicator).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(model.status).font(.headline)
            }
            Text("Press \(Self.label(for: model.config.shortcut)) and talk")
                .font(.subheadline).foregroundStyle(.secondary)
                .padding(.leading, 16)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    /// What is on at the moment, to read, and the way to change it.
    private var settings: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Settings").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            value(
                "Cleanup", model.config.cleanup.enabled ? "On" : "Off", key: model.config.shortcut.cleanupKey)
            value(
                "Review Before Inserting", model.config.review ? "On" : "Off",
                key: model.config.shortcut.reviewKey)
            value("Format Numbers", model.config.numbers ? "On" : "Off")
            value("Dictation Pill", model.config.pill.position.rawValue.capitalized)
            Button {
                dismiss()
                // Without this the window opens behind the app in front.
                NSApp.activate()
                openWindow(id: MenuApp.settings)
                SettingsWindow.bringForward()
            } label: {
                Label("Open Settings…", systemImage: "gearshape").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.top, 6)
        }
        .padding(.horizontal, 14)
    }

    private func value(_ name: String, _ value: String, key: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(name)
            if let key { KeyHint(key: key) }
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var separator: some View {
        Divider().padding(.horizontal, 14).padding(.vertical, 5)
    }

    private func row(_ title: String, keys: String = "", action: @escaping () -> Void) -> some View {
        Button {
            dismiss()
            action()
        } label: {
            HStack {
                Text(title)
                Spacer()
                Text(keys).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(MenuRowStyle())
    }

    /// A shortcut as people read it: "Right Option", or "⌃⌘V" for a combination.
    static func label(for shortcut: String) -> String {
        if shortcut.contains("+") { return symbols(for: shortcut) }
        return shortcut.replacingOccurrences(of: "_", with: " ").capitalized
    }

    /// The dictation shortcut, saying so when it takes two presses.
    static func label(for shortcut: Config.Shortcut) -> String {
        label(for: shortcut.key) + (shortcut.startsOnSecondPress ? " twice" : "")
    }

    /// "control+command+v" as macOS writes it in menus: "⌃⌘V".
    static func symbols(for combo: String) -> String {
        let parts = combo.lowercased().split(separator: "+").map(String.init)
        let modifiers = [("control", "⌃"), ("option", "⌥"), ("shift", "⇧"), ("command", "⌘")]
        let held = modifiers.filter { name, _ in parts.contains { $0.hasSuffix(name) } }.map(\.1)
        let keys = parts.filter { part in !modifiers.contains { name, _ in part.hasSuffix(name) } }
        return (held + keys.map(\.capitalized)).joined()
    }

    /// Graduation Labs' bear and wordmark, to be drawn in one of the panel's own colors.
    private static let bundledMark: NSImage? = {
        guard let url = Bundle.main.url(forResource: "lockup-white", withExtension: "svg"),
            let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 108, height: 20)
        return image
    }()

    private func quit() {
        // Unloads the service, so that launchd does not keep waiting for it.
        _ = try? Service().stop()
        NSApp.terminate(nil)
    }
}

/// A row that lights up under the pointer, as in the system's panels. SwiftUI has no style for this.
private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: Configuration
        @State private var hovered = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    .primary.opacity(configuration.isPressed ? 0.18 : hovered ? 0.1 : 0),
                    in: .rect(cornerRadius: 6)
                )
                .contentShape(.rect)
                .onHover { hovered = $0 }
                .padding(.horizontal, 6)
        }
    }
}
