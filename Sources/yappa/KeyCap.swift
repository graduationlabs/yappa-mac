import SwiftUI

/// A key of the keyboard, drawn as one. It takes the font and the color around it.
struct KeyCap<Label: View>: View {
    @ViewBuilder let label: Label

    var body: some View {
        label
            .fontWeight(.medium)
            .padding(.horizontal, 4)
            .padding(.vertical, 1)
            .frame(minWidth: 18)
            .background {
                RoundedRectangle(cornerRadius: 4).fill(.quaternary)
                    .shadow(color: .black.opacity(0.6), radius: 0, y: 1)
            }
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(.tertiary) }
    }
}

extension KeyCap where Label == Text {
    /// The key as the config file names it: "c" shows as C.
    init(_ key: String) {
        self.init { Text(key.count == 1 ? key.uppercased() : key.capitalized) }
    }
}

/// The key that switches something while dictating, drawn as a key.
struct KeyHint: View {
    let key: String

    var body: some View {
        // Aligned by the letters, so that the name, the word and the key stand on one line.
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text("Shortcut")
            KeyCap(key)
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Press \(key) while dictating")
    }
}
