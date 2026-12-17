import AppKit
import SwiftUI
import YappaCore

/// The settings window: one page of sections, all standard controls. The names are still to come.
struct SettingsView: View {
    let model: MenuModel
    @Environment(\.openWindow) private var openWindow
    @State private var failures: [Diagnosis.Check] = []
    @State private var checking = true
    @State private var noticesShown = false
    @State private var privacyShown = false
    @State private var namesShown = false
    @State private var nameCount = 0

    var body: some View {
        Form {
            if model.broken {
                Text("The config file has a mistake, so nothing can be saved. Run `yappa doctor`.")
                    .foregroundStyle(.orange)
            } else if let problem = model.problem {
                Text("Not saved: \(problem)").foregroundStyle(.orange)
            }
            Section("Dictation Pill") {
                Slider(value: model.binding(\.pill.glassOpacity), in: 0...1) {
                    Text("Pill Transparency")
                }
                PillChoices(model: model)
            }
            Section {
                // A form's own row would line the name up with the selector's top.
                HStack {
                    Text("Speech Model")
                    Spacer()
                    Picker("Speech Model", selection: model.binding(\.speech.model)) {
                        Text("Parakeet").tag(Config.Speech.Model.parakeet)
                        Text("Apple").tag(Config.Speech.Model.apple)
                    }
                    .selector()
                    .labelsHidden()
                    .fixedSize()
                }
                if let status = model.speechStatus, status.isNews {
                    ModelStatusView(
                        status: status, size: model.speechSize, download: model.downloadSpeech,
                        name: "the speech model"
                    )
                    .padding(.leading, 16)
                }
                Toggle(isOn: model.binding(\.cleanup.enabled)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Cleanup")
                        KeyHint(key: model.config.shortcut.cleanupKey)
                    }
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text("Cleanup Model")
                        Text("S1-mini by Superwhisper is a 645 MB download.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("Cleanup Model", selection: model.binding(\.cleanup.model)) {
                        Text("S1-mini").tag(Config.Cleanup.Model.s1Mini)
                        if WalkthroughView.offersApple(model.config) {
                            Text("Apple").tag(Config.Cleanup.Model.apple)
                        }
                    }
                    .selector()
                    .labelsHidden()
                    .fixedSize()
                }
                .padding(.leading, 16)
                .disabled(!model.config.cleanup.enabled)
                .opacity(model.config.cleanup.enabled ? 1 : 0.5)
                if model.config.cleanup.model == .s1Mini, let status = model.cleanupStatus, status.isNews {
                    ModelStatusView(
                        status: status, size: "645 MB", download: model.downloadCleanup,
                        name: "S1-mini by Superwhisper"
                    )
                    .padding(.leading, 32)
                    .disabled(!model.config.cleanup.enabled)
                    .opacity(model.config.cleanup.enabled ? 1 : 0.5)
                }
                Toggle(isOn: model.binding(\.review)) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Review Before Inserting")
                        KeyHint(key: model.config.shortcut.reviewKey)
                    }
                }
                Toggle("Format Numbers", isOn: model.binding(\.numbers))
            } header: {
                Text("Dictation")
            } footer: {
                Text(
                    "Press a shortcut while dictating to switch it for that dictation. Format Numbers "
                        + "writes “twenty five” as “25”, in English, German, Spanish and French only.")
            }
            Section("Names") {
                HStack {
                    VStack(alignment: .leading) {
                        Text("Name Dictionary")
                        Text(nameCount == 1 ? "1 name" : "\(nameCount) names")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Edit…") { namesShown = true }
                }
            }
            shortcuts
            Section("App") {
                Toggle("Start at Login", isOn: model.binding(\.app.startAtLogin))
                Toggle("Start, Finish and Alert Sounds", isOn: model.binding(\.sounds))
            }
            Section("Permissions") {
                permission("Microphone", granted: model.microphone, pane: "Privacy_Microphone")
                permission("Accessibility", granted: model.accessibility, pane: "Privacy_Accessibility")
            }
            checks
            CommandsSection()
            HistorySection(model: model)
            UninstallSection()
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
        .frame(minWidth: 720, minHeight: 480)
        .windowFullScreenBehavior(.disabled)
        .windowResizeBehavior(.enabled)
        .background(DockWhileOpen())
        .onDisappear { model.stopRecording() }
        .task { await check() }
        .sheet(isPresented: $noticesShown) { notices }
        .sheet(isPresented: $privacyShown) {
            textSheet(YappaCore.About.privacyText, isPresented: $privacyShown)
        }
        .sheet(isPresented: $namesShown, onDismiss: countNames) { NamesSheet() }
        .onAppear(perform: countNames)
    }

    private func countNames() {
        nameCount = (try? NameDictionary.load().entries.count) ?? 0
    }

    private var shortcuts: some View {
        Section("Shortcuts") {
            shortcut("Dictation", \.shortcut.key)
            if model.config.shortcut.canPressTwice {
                Toggle(isOn: model.binding(\.shortcut.pressTwice)) {
                    Text("Press Twice to Start")
                    Text("For a key that other apps use too. A single press stops.")
                }
            }
            Picker("Recording Mode", selection: model.binding(\.shortcut.mode)) {
                Text("Automatic: hold, or tap on and off").tag(Config.Shortcut.Mode.auto)
                Text("Hold to talk").tag(Config.Shortcut.Mode.hold)
                Text("Tap to start and stop").tag(Config.Shortcut.Mode.tap)
            }
            Picker(selection: model.binding(\.shortcut.silenceTimeout)) {
                ForEach(silences, id: \.self) { seconds in
                    Text(seconds == 0 ? "Never" : "\(seconds) seconds").tag(seconds)
                }
            } label: {
                Text("Auto Stop")
                Text(model.config.shortcut.autoStopNote)
            }
            .disabled(model.config.shortcut.mode == .hold)
            shortcut("Paste Last Dictation", \.shortcut.pasteLastKey)
            shortcut("Add Selected Word to Names", \.shortcut.addWordKey)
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
            HStack {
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
                Spacer()
                Button("Check Again") { Task { await check() } }.disabled(checking)
            }
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Name") {
                // Text that happens to open something, and does not look it.
                Text("Yappa").onTapGesture {
                    if let url = URL(string: YappaCore.About.easterEgg) { NSWorkspace.shared.open(url) }
                }
            }
            LabeledContent("Version", value: Version.current)
            LabeledContent("License", value: "MIT")
            LabeledContent("Source") {
                if let url = URL(string: YappaCore.About.repository) {
                    Link("GitHub", destination: url)
                }
            }
            HStack {
                Text("Walkthrough")
                Spacer()
                Button("Show Again") {
                    openWindow(id: WalkthroughView.window)
                    SettingsWindow.bringForward()
                }
            }
            HStack {
                Text("Models and Libraries")
                Spacer()
                Button("Notices…") { noticesShown = true }
            }
            HStack {
                Text("Privacy & Terms")
                Spacer()
                Button("View…") { privacyShown = true }
            }
        }
    }

    private var notices: some View {
        textSheet(YappaCore.Notices.text, isPresented: $noticesShown)
    }

    private func textSheet(_ content: String, isPresented: Binding<Bool>) -> some View {
        VStack(alignment: .trailing) {
            ScrollView {
                Text(content).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Done") { isPresented.wrappedValue = false }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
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
        return HStack {
            VStack(alignment: .leading) {
                Text(name)
                if taken {
                    Text("macOS already uses this.").font(.subheadline).foregroundStyle(.orange)
                }
            }
            Spacer()
            if model.recording == key {
                Text("Press the keys, or Escape").foregroundStyle(.secondary)
                Button("Cancel") { model.stopRecording() }
            } else {
                Text(MenuContent.label(for: value))
                // Keys can only be read once Accessibility is granted.
                Button("Change…") { model.startRecording(key) }.disabled(!model.listening)
            }
        }
    }

    private func permission(_ name: String, granted: Bool, pane: String) -> some View {
        HStack {
            Text(name)
            Spacer()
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

/// The bear and the credit at the foot of the page, the lab's name set as its wordmark.
struct Signature: View {
    var resources = Bundle.main.resourceURL

    static func year(_ date: Date = .now) -> Int {
        Calendar(identifier: .gregorian).component(.year, from: date)
    }

    var body: some View {
        Button {
            if let url = URL(string: YappaCore.About.website) { NSWorkspace.shared.open(url) }
        } label: {
            VStack(spacing: 8) {
                mark("bear", width: 40, height: 40)
                HStack(spacing: 4) {
                    Text("a")
                    mark("wordmark-white", width: 116, height: 13)
                        // Its baseline is a little above the text's when both are centered.
                        .offset(y: 1.5)
                    // Written out, so that the year has no thousands separator.
                    Text(verbatim: "production, \(Self.year()).")
                }
                .font(.system(size: 12))
            }
            // One solid color for the words and the marks: a see-through one draws the marks dimmer.
            // The app is always dark, so a fixed gray does.
            .foregroundStyle(Color(white: 0.64))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .help("graduationlabs.co")
        .accessibilityLabel("a graduation labs production, \(Self.year()). graduationlabs.co")
    }

    /// One of the lab's marks, drawn in the text's color.
    @ViewBuilder
    private func mark(_ name: String, width: CGFloat, height: CGFloat) -> some View {
        if let url = resources?.appending(path: "\(name).svg"), let image = NSImage(contentsOf: url) {
            Image(nsImage: image).resizable().renderingMode(.template).scaledToFit()
                .frame(width: width, height: height)
        }
    }
}

/// Puts the settings window in front of other apps' windows. An app that has only just stopped being a
/// menu bar item is not always brought forward when asked.
@MainActor
enum SettingsWindow {
    static weak var current: NSWindow?

    static func bringForward() {
        NSApp.setActivationPolicy(.regular)
        Task {
            try? await Task.sleep(for: .milliseconds(150))
            NSApp.activate()
            current?.makeKeyAndOrderFront(nil)
            current?.orderFrontRegardless()
        }
    }
}

/// While one of its windows is open Yappa is an ordinary app, with its icon in the Dock and a menu bar. Closing
/// it leaves only the menu bar item again. The window does not go full screen.
struct DockWhileOpen: NSViewRepresentable {
    /// Whether it can be resized and maximized.
    var resizable = true

    final class View: NSView {
        var resizable = true

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            SettingsWindow.current = window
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
                if self?.resizable == true {
                    window.styleMask.insert(.resizable)
                } else {
                    window.styleMask.remove(.resizable)
                }
                // Without full screen, the green button maximizes.
                window.collectionBehavior.remove([.fullScreenPrimary, .fullScreenAuxiliary])
                window.collectionBehavior.insert(.fullScreenNone)
            }
        }

        @objc private func closed() {
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func makeNSView(context: Context) -> View {
        let view = View()
        view.resizable = resizable
        return view
    }

    func updateNSView(_ view: View, context: Context) {}
}

extension View {
    /// The system's selector: macOS 27's tabs style, or the segmented control before it. Large, so a capsule.
    @ViewBuilder
    func selector() -> some View {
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

extension Config.Shortcut {
    /// What the chosen way of recording does.
    var modeNote: String {
        switch mode {
        case .auto: "Hold to talk, or tap on and off"
        case .hold: "Records while you hold the key"
        case .tap: "Tap to start, tap to stop"
        }
    }

    /// When a dictation stops by itself. It never does while the key is held.
    var autoStopNote: String {
        if mode == .hold { return "Not used: letting go stops" }
        if silenceTimeout == 0 { return "You stop it yourself" }
        let silence = "after \(silenceTimeout) s of silence"
        return mode == .auto
            ? "When tapped on, \(silence)" : silence.prefix(1).uppercased() + silence.dropFirst()
    }
}
