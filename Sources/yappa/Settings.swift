import SwiftUI
import YappaCore

/// The settings window. For now it has the everyday switches; the other tabs are still to come.
struct SettingsView: View {
    let model: MenuModel

    var body: some View {
        Form {
            Section("Dictation") {
                Toggle("Cleanup", isOn: setting(\.cleanup.enabled))
                Toggle("Review Before Inserting", isOn: setting(\.review))
                Toggle("Numbers as Digits", isOn: setting(\.numbers))
            }
            Section("Pill") {
                Picker("Position", selection: setting(\.pill.position)) {
                    Text("Top").tag(Config.Pill.Position.top)
                    Text("Bottom").tag(Config.Pill.Position.bottom)
                    Text("Floating").tag(Config.Pill.Position.floating)
                }
            }
            if model.broken {
                Text("The config file has a mistake, so nothing can be saved. Run `yappa doctor`.")
                    .foregroundStyle(.orange)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
    }

    private func setting<Value: Equatable>(_ key: WritableKeyPath<Config, Value>) -> Binding<Value> {
        Binding(get: { model.config[keyPath: key] }, set: { model.set(key, to: $0) })
    }
}
