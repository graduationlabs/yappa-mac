import AppKit
import SwiftUI
import YappaCore

/// The name dictionary: what is in it, and how to add to it.
struct NamesSheet: View {
    var file = NameDictionary.defaultFile
    @Environment(\.dismiss) private var dismiss
    @State private var names = NameDictionary()
    @State private var spelled = ""
    @State private var heard = ""
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Form {
                if let problem { Text(problem).foregroundStyle(.orange) }
                Section("Add a Name") {
                    TextField("Your spelling", text: $spelled)
                    TextField("Heard as (optional)", text: $heard)
                    Button("Add") { add() }.disabled(spelled.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Section("Names") {
                    if names.entries.isEmpty { Text("No names yet.").foregroundStyle(.secondary) }
                    ForEach(names.entries, id: \.self) { entry in
                        LabeledContent {
                            Button("Remove") { change { $0.remove(entry.spelled) } }
                        } label: {
                            Text(entry.spelled)
                            if let heard = entry.heard { Text("Heard as \(heard)") }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .onSubmit(add)
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).padding([.trailing, .bottom], 20)
        }
        .buttonStyle(.glass)
        .frame(width: 480, height: 440)
        .onAppear {
            do { names = try NameDictionary.load(from: file) } catch { problem = "\(error)" }
        }
    }

    private func add() {
        change { $0.add(spelled, heard: heard) }
        spelled = ""
        heard = ""
    }

    /// Changes the file, on top of whatever was added to it in the meantime.
    private func change(_ edit: (inout NameDictionary) -> Void) {
        do {
            var next = try NameDictionary.load(from: file)
            edit(&next)
            try next.save(to: file)
            names = next
            problem = nil
        } catch {
            problem = "Not saved: \(error)"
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
