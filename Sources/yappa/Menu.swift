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

    /// Green when ready, yellow on the way there, orange when something needs doing.
    var indicator: Color {
        if broken || !listening { return .orange }
        return loaded ? .green : .yellow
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

/// The menu bar item and its panel, laid out like the system's own, such as Focus.
struct MenuApp: App {
    var body: some Scene {
        MenuBarExtra("Yappa", systemImage: "text.bubble") {
            if let model = MenuModel.shared { MenuContent(model: model) }
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuContent: View {
    let model: MenuModel
    var bear = Self.bundledBear
    @Environment(\.dismiss) private var dismiss

    private static let website = URL(string: "https://graduationlabs.co")!

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            separator
            row("Paste Last Dictation") {
                // Once the panel is gone, so that the text goes to the app underneath.
                Task {
                    try? await Task.sleep(for: .milliseconds(200))
                    model.pasteLast()
                }
            }
            // The settings window is still to come.
            row("Open Config File…", action: openConfig)
            row("About Yappa", action: about)
            row("Quit Yappa", action: quit)
            if let bear {
                separator
                Button {
                    dismiss()
                    NSWorkspace.shared.open(Self.website)
                } label: {
                    Image(nsImage: bear).renderingMode(.template).foregroundStyle(.primary.opacity(0.75))
                }
                .buttonStyle(.plain)
                .help("graduationlabs.co")
                .accessibilityLabel("graduationlabs.co")
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
        }
        .padding(.vertical, 8)
        .frame(width: 260)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Circle().fill(model.indicator).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(model.status).font(.headline)
            }
            Text("Press \(Self.name(of: model.config.shortcut.key)) and talk")
                .font(.subheadline).foregroundStyle(.secondary)
                .padding(.leading, 16)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private var separator: some View {
        Divider().padding(.horizontal, 14).padding(.vertical, 5)
    }

    private func row(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title) {
            dismiss()
            action()
        }
        .buttonStyle(MenuRowStyle())
    }

    /// "right_option" as it is written on a Mac: "Right Option".
    private static func name(of shortcut: String) -> String {
        shortcut.split(separator: "+").map { $0.replacingOccurrences(of: "_", with: " ").capitalized }
            .joined(separator: " ")
    }

    /// Graduation Labs' bear, to be drawn in one of the panel's own colors.
    private static let bundledBear: NSImage? = {
        guard let url = Bundle.main.url(forResource: "bear-white", withExtension: "svg"),
            let image = NSImage(contentsOf: url)
        else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 32, height: 27)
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
