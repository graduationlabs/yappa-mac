import AppKit
import SwiftUI
import YappaCore

/// The name dictionary, listed on the page and added to with the system's own dialog, as Sage does tags.
struct NamesSection: View {
    var file = NameDictionary.defaultFile
    @State private var names = NameDictionary()
    @State private var editing = false
    /// The entry being changed, or nil while a new one is added.
    @State private var original: NameDictionary.Entry?
    @State private var spelled = ""
    @State private var heard = ""
    @State private var problem: String?

    var body: some View {
        Section {
            if let problem { Text(problem).foregroundStyle(.orange) }
            ForEach(names.entries, id: \.self) { entry in
                LabeledContent {
                    Button("Edit", systemImage: "pencil") { edit(entry) }
                        .labelStyle(.iconOnly)
                    Button("Remove", systemImage: "trash") { change { $0.remove(entry) } }
                        .labelStyle(.iconOnly)
                } label: {
                    Text(entry.spelled)
                    if let heard = entry.heard { Text("Heard as \(heard)") }
                }
            }
            Button("Add Name…") { edit(nil) }
        } header: {
            Text("Names")
        } footer: {
            Text("Names and terms Yappa should spell your way.")
        }
        .onAppear { change { _ in } }
        .alert(original == nil ? "New Name" : "Edit Name", isPresented: $editing) {
            TextField("Your spelling", text: $spelled)
            TextField("Heard as (optional)", text: $heard)
            Button(original == nil ? "Add" : "Save") { save() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func edit(_ entry: NameDictionary.Entry?) {
        original = entry
        spelled = entry?.spelled ?? ""
        heard = entry?.heard ?? ""
        editing = true
    }

    private func save() {
        guard !spelled.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        change {
            if let original { $0.remove(original) }
            $0.add(spelled, heard: heard)
        }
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

    private static let commands = [
        ("yappa status", "Whether it is running, and its permissions"),
        ("yappa start", "Start the background service"),
        ("yappa stop", "Stop it until the next login"),
        ("yappa doctor", "Check permissions, models and shortcuts"),
        ("yappa stats", "Your dictation numbers"),
        ("yappa words list", "The name dictionary"),
        ("yappa shortcut", "Change the dictation shortcut"),
    ]

    private var executable: String? { Bundle.main.executableURL?.resolvingSymlinksInPath().path }

    var body: some View {
        Section("Command Line") {
            LabeledContent {
                Button(installed == nil ? "Install" : "Reinstall") { install() }
            } label: {
                Text("The yappa command")
                if let installed { Text("Installed at \(installed.path)") }
                if let problem { Text(problem).foregroundStyle(.orange) }
            }
            DisclosureGroup("Commands") {
                ForEach(Self.commands, id: \.0) { command, what in
                    LabeledContent {
                        Button("Copy", systemImage: "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(command, forType: .string)
                        }
                        .labelStyle(.iconOnly)
                        .help("Copy \(command)")
                    } label: {
                        Text(command).monospaced()
                        Text(what)
                    }
                }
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
