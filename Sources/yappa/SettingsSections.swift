import AppKit
import SwiftUI
import YappaCore

/// The name dictionary, in a sheet on the settings window: a list that can grow long stays off the page.
struct NamesSheet: View {
    var file = NameDictionary.defaultFile
    @Environment(\.dismiss) private var dismiss
    @State private var names = NameDictionary()
    /// The row being changed, or nil while a new name is typed.
    @State private var selected: NameDictionary.Entry.ID?
    @State private var spelled = ""
    @State private var heard = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Name Dictionary").font(.headline)
                Text("Names and terms Yappa should spell your way.").foregroundStyle(.secondary)
            }
            Table(names.entries, selection: $selected) {
                TableColumn("Your Spelling", value: \.spelled)
                TableColumn("Heard As") { Text($0.heard ?? "").foregroundStyle(.secondary) }
            }
            HStack {
                TextField("Your spelling", text: $spelled)
                TextField("Heard as (optional)", text: $heard)
                Button(selected == nil ? "Add" : "Save") { save() }
                    .disabled(spelled.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .textFieldStyle(.roundedBorder)
            .onSubmit(save)
            if let problem { Text(problem).foregroundStyle(.orange) }
            HStack {
                Button("Remove") { remove() }.disabled(selected == nil)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 560, height: 420)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .onAppear { change { _ in } }
        // A chosen row is put in the fields to be changed.
        .onChange(of: selected) {
            spelled = selected?.spelled ?? ""
            heard = selected?.heard ?? ""
        }
    }

    private func save() {
        guard !spelled.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        change {
            if let selected { $0.remove(selected) }
            $0.add(spelled, heard: heard)
        }
        selected = nil
        spelled = ""
        heard = ""
    }

    private func remove() {
        guard let entry = selected else { return }
        change { $0.remove(entry) }
        selected = nil
    }

    /// Changes the file, on top of whatever was added to it in the meantime.
    private func change(_ edit: (inout NameDictionary) -> Void) {
        do {
            var next = try NameDictionary.load(from: file)
            let before = next
            edit(&next)
            if next != before { try next.save(to: file) }
            names = next
            problem = nil
        } catch {
            problem = "The names could not be read or saved: \(error)"
        }
    }
}

/// Installing the `yappa` command, and its commands to copy.
struct CommandsSection: View {
    @State private var installed: URL?
    @State private var problem: String?
    @State private var showCommands = false

    private static let commands = [
        ("yappa status", "Whether it is running, and its permissions"),
        ("yappa start", "Start the background service"),
        ("yappa stop", "Stop it until the next login"),
        ("yappa doctor", "Check permissions, models and shortcuts"),
        ("yappa stats", "Your dictation numbers"),
        ("yappa words list", "The name dictionary"),
        ("yappa shortcut", "Change the dictation shortcut"),
        ("yappa uninstall", "Remove downloaded models, config, and stats"),
    ]

    private var executable: String? { Bundle.main.executableURL?.resolvingSymlinksInPath().path }

    var body: some View {
        Section("Command Line") {
            HStack {
                VStack(alignment: .leading) {
                    Text("The yappa command")
                    if let installed {
                        Text("Installed at \(installed.path)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let problem { Text(problem).font(.subheadline).foregroundStyle(.orange) }
                }
                Spacer()
                Button(installed == nil ? "Install" : "Reinstall") { install() }
            }
            DisclosureGroup(isExpanded: $showCommands) {
                ForEach(Self.commands, id: \.0) { command, what in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(command).monospaced()
                            Text(what).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Copy", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(command, forType: .string)
                        }
                        .labelStyle(.iconOnly)
                        .help("Copy \(command)")
                    }
                }
            } label: {
                HStack {
                    Text("Commands")
                    Spacer()
                }
                .contentShape(Rectangle())
                .onTapGesture { withAnimation { showCommands.toggle() } }
            }
        }
        .onAppear { installed = executable.flatMap { CommandInstall.installed(executable: $0) } }
    }

    private func install() {
        guard let executable else { return }
        do {
            let link = try CommandInstall.install(executable: executable)
            installed = link
            problem =
                link.path.contains("/.local/bin/") ? "Add ~/.local/bin to your PATH to use it." : nil
        } catch {
            problem = "\(error)"
        }
    }
}

struct UninstallSection: View {
    @State private var confirming = false
    @State private var done = false

    var body: some View {
        Section("Uninstall") {
            HStack {
                VStack(alignment: .leading) {
                    Text("Prepare for uninstallation")
                    Text(
                        done
                            ? "All files are purged. You can now move Yappa to the Trash, or run brew uninstall."
                            : "Deletes downloaded models, configuration, and stats."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Prepare for Uninstallation…", role: .destructive) {
                    confirming = true
                }
                .disabled(done)
            }
        }
        .alert("Prepare for Uninstallation?", isPresented: $confirming) {
            Button("Delete Data", role: .destructive) {
                _ = try? UninstallCleanup.removeAll()
                done = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "All downloaded models, configuration, and stats will be permanently deleted. This cannot be undone."
            )
        }
    }
}

struct HistorySection: View {
    @Bindable var model: MenuModel
    @State private var confirmingTurnOff = false

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { model.config.history.enabled },
            set: { newValue in
                if newValue {
                    Task {
                        if await DeviceAuth.authenticate(reason: "Enable encrypted dictation history") {
                            model.binding(\.history.enabled).wrappedValue = true
                        }
                    }
                } else if HistoryStore().hasEntries {
                    confirmingTurnOff = true
                } else {
                    model.binding(\.history.enabled).wrappedValue = false
                }
            }
        )
    }

    var body: some View {
        Section("History") {
            Toggle("Encrypted History", isOn: enabledBinding)
            if HistoryStore().hasEntries {
                HStack {
                    Text("Export decrypted history as JSON")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Export…") {
                        Task { await exportHistory(clearAfter: false) }
                    }
                }
            }
        }
        .alert("Turn Off History?", isPresented: $confirmingTurnOff) {
            Button("Export & Delete") {
                Task { await exportHistory(clearAfter: true) }
            }
            Button("Delete History", role: .destructive) {
                Task {
                    if await DeviceAuth.authenticate(reason: "Delete encrypted dictation history") {
                        try? HistoryStore().clear()
                        model.binding(\.history.enabled).wrappedValue = false
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Export your existing history before deleting it, or delete it now.")
        }
    }

    @MainActor
    private func exportHistory(clearAfter: Bool) async {
        guard await DeviceAuth.authenticate(reason: "Export encrypted dictation history") else { return }
        let store = HistoryStore()
        guard let data = try? store.exportJSON(retentionDays: model.config.history.keepDays) else {
            return
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "yappa-history.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url, options: .atomic)
        if clearAfter {
            try? store.clear()
            model.binding(\.history.enabled).wrappedValue = false
        }
    }
}
