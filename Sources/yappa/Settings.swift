import AppKit
import SwiftUI
import YappaCore

/// The settings window: a sidebar and one page at a time, all standard controls.
/// Names, Commands and About are still to come.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case dictation = "Dictation"
        case pill = "Pill"

        var id: Self { self }

        var icon: String {
            switch self {
            case .general: "gearshape"
            case .dictation: "waveform"
            case .pill: "capsule"
            }
        }
    }

    let model: MenuModel
    /// The window opens on the page it was left on.
    @AppStorage("settings.page") private var page = Page.general

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(page.rawValue, systemImage: page.icon).tag(page)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            Form {
                if model.broken {
                    Text("The config file has a mistake, so nothing can be saved. Run `yappa doctor`.")
                        .foregroundStyle(.orange)
                } else if let problem = model.problem {
                    Text("Not saved: \(problem)").foregroundStyle(.orange)
                }
                switch page {
                case .general: GeneralPage(model: model)
                case .dictation: dictation
                case .pill: pill
                }
            }
            .formStyle(.grouped)
            .buttonStyle(.glass)
            .navigationTitle(page.rawValue)
        }
        // Switches and selectors as in Sage on the Mac; capsule buttons to go with them.
        .toggleStyle(.switch)
        .buttonBorderShape(.capsule)
        .frame(minWidth: 680, minHeight: 480)
        .background(DockWhileOpen())
    }

    private var dictation: some View {
        Section {
            Toggle("Cleanup", isOn: model.binding(\.cleanup.enabled))
            Toggle("Review Before Inserting", isOn: model.binding(\.review))
            Toggle("Numbers as Digits", isOn: model.binding(\.numbers))
        } footer: {
            Text("Numbers are written as digits in English, German, Spanish and French only.")
        }
    }

    private var pill: some View {
        Section {
            Picker("Position", selection: model.binding(\.pill.position)) {
                Text("Top").tag(Config.Pill.Position.top)
                Text("Bottom").tag(Config.Pill.Position.bottom)
                Text("Floating").tag(Config.Pill.Position.floating)
            }
            .selector()
            .labelsHidden()
            // Spans the row, as in Sage.
            .buttonSizing(.flexible)
        } header: {
            Text("Position")
        }
    }
}

private struct GeneralPage: View {
    let model: MenuModel
    @State private var checks: [Diagnosis.Check] = []
    @State private var checking = false

    var body: some View {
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
        .onDisappear { model.stopRecording() }
        Section("Permissions") {
            permission("Microphone", granted: model.microphone, pane: "Privacy_Microphone")
            permission("Accessibility", granted: model.accessibility, pane: "Privacy_Accessibility")
        }
        Section {
            ForEach(checks, id: \.text) { check in
                Label {
                    Text(check.text)
                    if let fix = check.fix { Text(fix).foregroundStyle(.secondary) }
                } icon: {
                    Image(
                        systemName: check.fix == nil ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
                    )
                    .foregroundStyle(check.fix == nil ? .green : .orange)
                }
            }
            Button(checking ? "Checking…" : "Check Again") { Task { await check() } }
                .disabled(checking)
        } header: {
            Text("Checks")
        }
        .task { await check() }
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
                Text("Granted").foregroundStyle(.secondary)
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
        checks = await Task.detached { Doctor.diagnosis().checks }.value
        checking = false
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

/// While the settings window is open Yappa is an ordinary app, with its icon in the Dock and a menu bar, which
/// is also what lets the window go full screen. Closing it leaves only the menu bar item again.
private struct DockWhileOpen: NSViewRepresentable {
    final class View: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            window.collectionBehavior.insert(.fullScreenPrimary)
            // A closed window that is opened again keeps its views, so both are watched.
            NotificationCenter.default.addObserver(
                self, selector: #selector(opened), name: NSWindow.didBecomeKeyNotification, object: window)
            NotificationCenter.default.addObserver(
                self, selector: #selector(closed), name: NSWindow.willCloseNotification, object: window)
            opened()
        }

        @objc private func opened() {
            guard NSApp.activationPolicy() != .regular else { return }
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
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
