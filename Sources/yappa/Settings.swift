import AppKit
import SwiftUI
import YappaCore

/// The settings window: one page of sections, all standard controls. The names are still to come.
struct SettingsView: View {
    let model: MenuModel
    @State private var failures: [Diagnosis.Check] = []
    @State private var checking = true
    @State private var noticesShown = false

    var body: some View {
        Form {
            if model.broken {
                Text("The config file has a mistake, so nothing can be saved. Run `yappa doctor`.")
                    .foregroundStyle(.orange)
            } else if let problem = model.problem {
                Text("Not saved: \(problem)").foregroundStyle(.orange)
            }
            Section("Appearance") {
                Picker("Appearance", selection: model.binding(\.app.appearance)) {
                    Text("Dark").tag(Config.App.Appearance.dark)
                    Text("Light").tag(Config.App.Appearance.light)
                    Text("System").tag(Config.App.Appearance.system)
                }
                .selector()
                .labelsHidden()
                // Spans the row, as in Sage.
                .buttonSizing(.flexible)
            }
            Section("App") {
                Toggle("Start at Login", isOn: model.binding(\.app.startAtLogin))
                Toggle("Start, Finish and Alert Sounds", isOn: model.binding(\.sounds))
            }
            shortcuts
            Section {
                Toggle("Cleanup", isOn: model.binding(\.cleanup.enabled))
                Toggle("Review Before Inserting", isOn: model.binding(\.review))
                Toggle("Numbers as Digits", isOn: model.binding(\.numbers))
            } header: {
                Text("Dictation")
            } footer: {
                Text("Numbers are written as digits in English, German, Spanish and French only.")
            }
            Section("Pill Position") {
                Picker("Pill Position", selection: model.binding(\.pill.position)) {
                    Text("Top").tag(Config.Pill.Position.top)
                    Text("Bottom").tag(Config.Pill.Position.bottom)
                    Text("Floating").tag(Config.Pill.Position.floating)
                }
                .selector()
                .labelsHidden()
                .buttonSizing(.flexible)
            }
            Section("Permissions") {
                permission("Microphone", granted: model.microphone, pane: "Privacy_Microphone")
                permission("Accessibility", granted: model.accessibility, pane: "Privacy_Accessibility")
            }
            checks
            about
            Section {
                Signature()
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        .buttonStyle(.glass)
        // Switches and selectors as in Sage on the Mac; capsule buttons to go with them.
        .toggleStyle(.switch)
        .buttonBorderShape(.capsule)
        .frame(minWidth: 520, minHeight: 480)
        .windowFullScreenBehavior(.enabled)
        .windowResizeBehavior(.enabled)
        .background(DockWhileOpen())
        .onDisappear { model.stopRecording() }
        .task { await check() }
        .sheet(isPresented: $noticesShown) { notices }
    }

    private var shortcuts: some View {
        Section("Shortcuts") {
            shortcut("Dictation", \.shortcut.key)
            Picker("Recording Mode", selection: model.binding(\.shortcut.mode)) {
                Text("Automatic: hold, or tap twice").tag(Config.Shortcut.Mode.auto)
                Text("Hold to talk").tag(Config.Shortcut.Mode.hold)
                Text("Tap to start and stop").tag(Config.Shortcut.Mode.tap)
            }
            Picker("Stop After Silence", selection: model.binding(\.shortcut.silenceTimeout)) {
                ForEach(silences, id: \.self) { seconds in
                    Text(seconds == 0 ? "Never" : "\(seconds) seconds").tag(seconds)
                }
            }
            shortcut("Paste Last Dictation", \.shortcut.pasteLastKey)
        }
    }

    /// One line when all is well; otherwise only what is wrong.
    private var checks: some View {
        Section("Checks") {
            ForEach(failures, id: \.text) { check in
                Label {
                    Text(check.text)
                    if let fix = check.fix { Text(fix).foregroundStyle(.secondary) }
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                }
            }
            LabeledContent {
                Button("Check Again") { Task { await check() } }.disabled(checking)
            } label: {
                if checking {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Checking…")
                    }
                } else if failures.isEmpty {
                    Label {
                        Text("All checks pass")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    }
                } else {
                    Text(failures.count == 1 ? "1 check failed" : "\(failures.count) checks failed")
                }
            }
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Version", value: Version.current)
            LabeledContent("License", value: "MIT")
            LabeledContent("Source") {
                if let url = URL(string: YappaCore.About.repository) {
                    Link("GitHub", destination: url)
                }
            }
            LabeledContent("Models and Libraries") {
                Button("Notices…") { noticesShown = true }
            }
        }
    }

    private var notices: some View {
        VStack(alignment: .trailing) {
            ScrollView {
                Text(YappaCore.Notices.text).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Done") { noticesShown = false }
                .buttonStyle(.glass)
                .keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(width: 520, height: 440)
    }

    /// The usual choices, and whatever else the config file says.
    private var silences: [Int] {
        Set([0, 3, 5, 7, 10, 15, model.config.shortcut.silenceTimeout]).sorted()
    }

    private func shortcut(_ name: String, _ key: WritableKeyPath<Config, String>) -> some View {
        let value = model.config[keyPath: key]
        let taken = (try? KeyCombo(value)).map(systemShortcuts().contains) ?? false
        return LabeledContent {
            if model.recording == key {
                Text("Press the keys, or Escape").foregroundStyle(.secondary)
                Button("Cancel") { model.stopRecording() }
            } else {
                Text(MenuContent.label(for: value))
                // Keys can only be read once Accessibility is granted.
                Button("Change…") { model.startRecording(key) }.disabled(!model.listening)
            }
        } label: {
            Text(name)
            if taken { Text("macOS already uses this.").foregroundStyle(.orange) }
        }
    }

    private func permission(_ name: String, granted: Bool, pane: String) -> some View {
        LabeledContent(name) {
            if granted {
                Text("Granted").foregroundStyle(.green)
            } else {
                Button("Open System Settings…") {
                    let link = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
                    if let url = URL(string: link) { NSWorkspace.shared.open(url) }
                }
            }
        }
    }

    private func check() async {
        checking = true
        // The checks take a moment; without a pause a second run only makes the row flicker.
        async let pause: Void? = try? Task.sleep(for: .milliseconds(600))
        let found = await Task.detached { Doctor.diagnosis().checks }.value
        _ = await pause
        failures = found.filter { $0.fix != nil }
        checking = false
    }
}

/// The bear and the credit at the foot of the page, as in Sage's settings.
struct Signature: View {
    static func credit(_ date: Date = .now) -> String {
        "A Graduation Labs production, \(Calendar(identifier: .gregorian).component(.year, from: date))."
    }

    var body: some View {
        Button {
            if let url = URL(string: YappaCore.About.website) { NSWorkspace.shared.open(url) }
        } label: {
            VStack(spacing: 8) {
                if let url = Bundle.main.url(forResource: "bear", withExtension: "svg"),
                    let bear = NSImage(contentsOf: url)
                {
                    Image(nsImage: bear).resizable().renderingMode(.template).scaledToFit()
                        .frame(width: 40, height: 40)
                }
                Text(Self.credit()).font(.system(size: 12))
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .help("graduationlabs.co")
    }
}

/// While the settings window is open Yappa is an ordinary app, with its icon in the Dock and a menu bar, which
/// is also what lets the window go full screen. Closing it leaves only the menu bar item again.
private struct DockWhileOpen: NSViewRepresentable {
    final class View: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            // A closed window that is opened again keeps its views, so both are watched.
            NotificationCenter.default.addObserver(
                self, selector: #selector(opened), name: NSWindow.didBecomeKeyNotification, object: window)
            NotificationCenter.default.addObserver(
                self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: window)
            opened()
        }

        @objc private func opened() {
            if NSApp.activationPolicy() != .regular {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate()
            }
            // Set each time the window comes forward, and after SwiftUI has had its turn.
            Task { @MainActor [weak self] in
                guard let window = self?.window else { return }
                window.styleMask.insert(.resizable)
                window.collectionBehavior.remove([.fullScreenNone, .fullScreenAuxiliary])
                window.collectionBehavior.insert(.fullScreenPrimary)
            }
        }

        @objc private func closed() {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func makeNSView(context: Context) -> View { View() }

    func updateNSView(_ view: View, context: Context) {}
}

extension View {
    /// The system's selector: macOS 27's tabs style, or the segmented control before it. Large, so a capsule.
    @ViewBuilder
    fileprivate func selector() -> some View {
        // The style is not in the SDK before Xcode 27.
        #if compiler(>=6.4)
            if #available(macOS 27.0, *) {
                pickerStyle(.tabs).controlSize(.large)
            } else {
                pickerStyle(.segmented).controlSize(.large)
            }
        #else
            pickerStyle(.segmented).controlSize(.large)
        #endif
    }
}

extension Config.App.Appearance {
    /// Nil follows the system.
    var system: NSAppearance? {
        switch self {
        case .dark: NSAppearance(named: .darkAqua)
        case .light: NSAppearance(named: .aqua)
        case .system: nil
        }
    }
}
