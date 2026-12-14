import AppKit
import SwiftUI
import YappaCore

/// The first run, in five steps. It changes the same settings as the settings window.
struct WalkthroughView: View {
    static let window = "walkthrough"
    static let steps = 5
    static let size = NSSize(width: 820, height: 600)
    private static let shown = "walkthrough.shown"

    /// Whether this is the first run.
    static func isNeeded(_ defaults: UserDefaults = .standard) -> Bool { !defaults.bool(forKey: shown) }

    /// Records that the walkthrough has been shown.
    static func markShown(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: shown)
    }

    let model: MenuModel
    @State var step: Int
    @State private var tried = ""
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: MenuModel, step: Int = 1) {
        self.model = model
        _step = State(initialValue: step)
    }

    var body: some View {
        VStack(spacing: 0) {
            dots.padding(.top, 14)
            page.frame(maxWidth: .infinity, maxHeight: .infinity)
            footer.padding([.horizontal, .bottom], 20)
        }
        .background { WalkthroughGlow(palette: model.config.pill.color) }
        .toggleStyle(.switch)
        .buttonBorderShape(.capsule)
        .frame(width: Self.size.width, height: Self.size.height)
        .windowFullScreenBehavior(.disabled)
        .background(DockWhileOpen(resizable: false))
        .onAppear {
            Self.markShown()
            model.playWelcome()
        }
        // It starts from the first step when shown again.
        .onDisappear {
            model.stopRecording()
            step = 1
        }
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(1...Self.steps, id: \.self) { number in
                Circle().fill(number == step ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step) of \(Self.steps)")
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case 1: welcome
        case 2: shortcut
        case 3: words
        case 4: pill
        default: trial
        }
    }

    private func heading(_ title: String, _ text: String, top: CGFloat = 14) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.system(size: 22, weight: .bold))
            Text(text).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, top)
        .padding(.horizontal, 40)
    }

    private func form(@ViewBuilder _ content: () -> some View) -> some View {
        Form(content: content).formStyle(.grouped).scrollContentBackground(.hidden).frame(maxWidth: 600)
    }

    private var welcome: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                .accessibilityHidden(true)
                .padding(.top, 14)
            heading(
                "Welcome to Yappa",
                "Yappa is a dictation app for your Mac. Everything stays on this Mac.\n"
                    + "Press a key, talk, and your words are typed where you are.", top: 0)
            form {
                Section {
                    permission(
                        "Microphone", "To hear you while you dictate", granted: model.microphone,
                        pane: "Privacy_Microphone")
                    permission(
                        "Accessibility", "To see the shortcut and type the words for you",
                        granted: model.accessibility, pane: "Privacy_Accessibility")
                }
                Section {
                    row("Speech Model", "Downloaded only when you press Download") {
                        Picker("Speech Model", selection: model.binding(\.speech.model)) {
                            Text("Parakeet").tag(Config.Speech.Model.parakeet)
                            Text("Apple").tag(Config.Speech.Model.apple)
                        }
                        .selector()
                        .labelsHidden()
                        .fixedSize()
                    }
                    ModelStatusView(
                        status: model.speechStatus ?? .preparing, size: model.speechSize,
                        download: model.downloadSpeech, name: "the speech model")
                }
            }
        }
    }

    private var shortcut: some View {
        VStack {
            heading("Your Shortcut", "One key or a combination. Click Change and press the new one.")
            form {
                Section {
                    row("Dictation", model.listening ? nil : "Grant Accessibility first, to change it.") {
                        if model.recording == \.shortcut.key {
                            Text("Press the keys, or Escape").foregroundStyle(.secondary)
                            Button("Cancel") { model.stopRecording() }.buttonStyle(.glass).controlSize(.large)
                        } else {
                            Text(MenuContent.label(for: model.config.shortcut.key)).font(.title3.bold())
                            Button("Change…") { model.startRecording(\.shortcut.key) }
                                .buttonStyle(.glass)
                                .controlSize(.large)
                                .disabled(!model.listening)
                        }
                    }
                    if model.config.shortcut.canPressTwice {
                        row("Press Twice", "For a key other apps use too; one press stops") {
                            Toggle("Press Twice", isOn: model.binding(\.shortcut.pressTwice)).labelsHidden()
                        }
                    }
                }
                Section {
                    row("Recording", model.config.shortcut.modeNote) {
                        Picker("Recording", selection: model.binding(\.shortcut.mode)) {
                            Text("Auto").tag(Config.Shortcut.Mode.auto)
                            Text("Hold").tag(Config.Shortcut.Mode.hold)
                            Text("Tap").tag(Config.Shortcut.Mode.tap)
                        }
                        .selector()
                        .labelsHidden()
                        .fixedSize()
                    }
                    row("Auto Stop", model.config.shortcut.autoStopNote) {
                        Picker("Auto Stop", selection: model.binding(\.shortcut.silenceTimeout)) {
                            ForEach(silences, id: \.self) { seconds in
                                Text(seconds == 0 ? "Never" : "\(seconds) s").tag(seconds)
                            }
                        }
                        .selector()
                        .labelsHidden()
                        .fixedSize()
                        .disabled(model.config.shortcut.mode == .hold)
                    }
                }
            }
        }
    }

    /// A name level with the middle of its control. A form's own row lines it up with the control's top.
    private func row(_ name: String, _ note: String? = nil, @ViewBuilder control: () -> some View)
        -> some View
    {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if let note { Text(note).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer()
            control()
        }
    }

    private var silences: [Int] {
        Set([0, 5, 7, 10, model.config.shortcut.silenceTimeout]).sorted()
    }

    private var words: some View {
        VStack {
            heading(
                "What Happens to Your Words",
                "Press a shortcut while dictating to switch it for that dictation.")
            form {
                Section {
                    Toggle(isOn: model.binding(\.cleanup.enabled)) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Cleanup")
                            KeyHint(key: model.config.shortcut.cleanupKey)
                        }
                        Text("Removes fillers and tidies English, on this Mac")
                    }
                    if model.config.cleanup.enabled {
                        row("Cleanup Model", "S1-mini by Superwhisper is a 645 MB download") {
                            Picker("Cleanup Model", selection: model.binding(\.cleanup.model)) {
                                Text("S1-mini").tag(Config.Cleanup.Model.s1Mini)
                                if Self.offersApple(model.config) {
                                    Text("Apple").tag(Config.Cleanup.Model.apple)
                                }
                            }
                            .selector()
                            .labelsHidden()
                            .fixedSize()
                        }
                        if model.config.cleanup.model == .s1Mini, let status = model.cleanupStatus {
                            ModelStatusView(
                                status: status, size: "645 MB", download: model.downloadCleanup,
                                name: "S1-mini by Superwhisper")
                            if status.isNews { waiting("Until then your words are typed as you say them.") }
                        }
                    }
                    Toggle(isOn: model.binding(\.review)) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Review Before Inserting")
                            KeyHint(key: model.config.shortcut.reviewKey)
                        }
                        Text("Read and edit in the pill, then press Return")
                    }
                    Toggle(isOn: model.binding(\.numbers)) {
                        Text("Format Numbers")
                        Text("“twenty five” as “25”, in English, German, Spanish and French only")
                    }
                    Toggle(isOn: model.binding(\.sounds)) {
                        Text("Sounds")
                        Text("When recording starts and stops")
                    }
                    Toggle(isOn: model.binding(\.history.enabled)) {
                        Text("Encrypted History")
                        Text("Saved on this Mac, exported with Touch ID or your password")
                    }
                }
            }
        }
    }

    private var pill: some View {
        VStack(spacing: 18) {
            heading("The Dictation Pill", "It shows your words as you talk, without taking the cursor.")
            PillChoices(model: model)
            Spacer()
        }
    }

    private var trial: some View {
        VStack {
            heading(
                "Try It",
                "Click into the box, press \(MenuContent.label(for: model.config.shortcut)) and say something."
            )
            form {
                if model.speechStatus != .ready {
                    Section {
                        Text("Your speech model is not ready yet. You can try it when this is done.")
                        ModelStatusView(
                            status: model.speechStatus ?? .preparing, size: model.speechSize,
                            download: model.downloadSpeech, name: "the speech model")
                    }
                } else if model.config.cleanup.enabled, model.config.cleanup.model == .s1Mini,
                    let status = model.cleanupStatus, status.isNews
                {
                    Section {
                        Text("S1-mini is not ready yet, so your words are typed as you say them.")
                        ModelStatusView(
                            status: status, size: "645 MB", download: model.downloadCleanup,
                            name: "S1-mini by Superwhisper")
                    }
                }
                Section {
                    TextEditor(text: $tried).font(.system(size: 14)).frame(height: 110)
                        .scrollContentBackground(.hidden)
                        .accessibilityLabel("Your first dictation")
                }
                Section {
                    Toggle(isOn: model.binding(\.app.startAtLogin)) {
                        Text("Start Yappa at Login")
                        Text("It lives in the menu bar")
                    }
                }
            }
        }
    }

    private func waiting(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(.secondary)
    }

    /// Not offered without Apple Intelligence, unless the config already names it.
    static func offersApple(_ config: Config) -> Bool {
        config.cleanup.model == .apple || AppleCleanup().unavailable == nil
    }

    private func permission(_ name: String, _ why: String, granted: Bool, pane: String) -> some View {
        LabeledContent {
            if granted {
                Text("Allowed").foregroundStyle(.green)
            } else {
                Button("Open System Settings…") {
                    let link = "x-apple.systempreferences:com.apple.preference.security?\(pane)"
                    if let url = URL(string: link) { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
        } label: {
            Text(name)
            Text(why)
        }
    }

    private var footer: some View {
        ZStack {
            Button {
                if let url = URL(string: YappaCore.About.website) { NSWorkspace.shared.open(url) }
            } label: {
                if let url = Bundle.main.url(forResource: "lockup-white", withExtension: "svg"),
                    let image = NSImage(contentsOf: url)
                {
                    Image(nsImage: image).resizable().renderingMode(.template).scaledToFit()
                        .frame(height: 30).foregroundStyle(Color(white: 0.64))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("graduationlabs.co")
            HStack {
                if step > 1 {
                    Button {
                        move(-1)
                    } label: {
                        footerLabel("Back")
                    }.buttonStyle(.glass)
                }
                Spacer()
                Button {
                    if step == Self.steps { dismissWindow(id: Self.window) } else { move(1) }
                } label: {
                    footerLabel(step == Self.steps ? "Done" : "Continue")
                }
                .buttonStyle(.glassProminent)
            }
            .controlSize(.large)
        }
    }

    /// One width, so that the button stays under the pointer from step to step.
    private func footerLabel(_ title: String) -> some View {
        Text(title).frame(width: 72)
    }

    private func move(_ by: Int) {
        model.stopRecording()
        step = min(max(step + by, 1), Self.steps)
    }
}
