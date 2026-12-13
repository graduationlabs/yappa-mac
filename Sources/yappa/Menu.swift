import AppKit
import Observation
import SwiftUI
import YappaCore

/// What the menu shows and changes. The config file stays the source of truth.
@Observable @MainActor
final class MenuModel {
    static var shared: MenuModel?

    private(set) var config: Config
    /// Whether the file cannot be read, in which case the menu must not overwrite it.
    private(set) var broken = false
    var listening = false
    var loaded = false
    @ObservationIgnored var onChange: (Config) -> Void = { _ in }
    @ObservationIgnored var pasteLast: () -> Void = {}
    @ObservationIgnored private let file: URL
    @ObservationIgnored private var changed: Date?

    init(config: Config, file: URL = Config.defaultFile) {
        self.config = config
        self.file = file
        changed = Self.modified(file)
    }

    var status: String {
        if broken { return "The config file has a mistake" }
        if !listening { return "Waiting for Accessibility permission" }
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
        config[keyPath: key] = value
        do {
            try config.save(to: file)
            changed = Self.modified(file)
            onChange(config)
        } catch {
            FileHandle.standardError.write(Data("could not save the config: \(error)\n".utf8))
        }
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

/// The menu bar item and its menu, all standard system controls.
struct MenuApp: App {
    var body: some Scene {
        MenuBarExtra("Yappa", systemImage: "text.bubble") {
            if let model = MenuModel.shared { MenuContent(model: model) }
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    let model: MenuModel

    private static let website = URL(string: "https://graduationlabs.co")!

    var body: some View {
        Text(model.status)
        Text("Press \(Self.name(of: model.config.shortcut.key)) and talk")
        Divider()
        Toggle("Cleanup", isOn: setting(\.cleanup.enabled))
        Toggle("Review Before Inserting", isOn: setting(\.review))
        Toggle("Numbers as Digits", isOn: setting(\.numbers))
        Divider()
        Picker("Pill Position", selection: setting(\.pill.position)) {
            Text("Top").tag(Config.Pill.Position.top)
            Text("Bottom").tag(Config.Pill.Position.bottom)
            Text("Floating").tag(Config.Pill.Position.floating)
        }
        .pickerStyle(.inline)
        Divider()
        Button("Paste Last Dictation") { model.pasteLast() }
        // The settings window is still to come.
        Button("Open Config File…") { openConfig() }
        Button("About Yappa") { about() }
        Divider()
        Button("Quit Yappa") { quit() }
        if let bear = Self.bear {
            Divider()
            Button {
                NSWorkspace.shared.open(Self.website)
            } label: {
                Image(nsImage: bear).accessibilityLabel("graduationlabs.co")
            }
        }
    }

    private func setting<Value: Equatable>(_ key: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(get: { model.config[keyPath: key] }, set: { model.set(key, to: $0) })
    }

    /// "right_option" as it is written on a Mac: "Right Option".
    private static func name(of shortcut: String) -> String {
        shortcut.split(separator: "+").map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
            .joined(separator: " ")
    }

    /// Graduation Labs' bear, drawn in the menu's own text color.
    private static let bear: NSImage? = {
        guard let url = Bundle.main.url(forResource: "bear-white", withExtension: "svg"),
            let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 22, height: 19)
        return image
    }()

    private func openConfig() {
        let file = Config.defaultFile
        if !FileManager.default.fileExists(atPath: file.path) { try? model.config.save() }
        NSWorkspace.shared.open(file)
    }

    private func about() {
        let credits = NSMutableAttributedString(string: "graduationlabs.co")
        credits.addAttribute(
            .link, value: Self.website, range: NSRange(location: 0, length: credits.length))
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Yappa", .applicationVersion: Version.current, .credits: credits,
        ])
    }

    private func quit() {
        // Unloads the service, so that launchd does not keep waiting for it.
        _ = try? Service().stop()
        NSApp.terminate(nil)
    }
}
