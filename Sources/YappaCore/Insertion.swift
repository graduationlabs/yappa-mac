/// What the cursor is in, as far as macOS can tell.
public enum InsertionTarget: Equatable, Sendable {
    case textField
    /// Something that cannot take text, such as a button.
    case noTextField
    /// Many apps do not say.
    case unknown
    case password

    /// Reads what macOS reports about the focused element. Only a certain answer counts: when in doubt the
    /// words are never at risk.
    public init(role: String?, subrole: String?, editable: Bool, secureInput: Bool) {
        let textRoles: Set = ["AXTextField", "AXTextArea", "AXComboBox"]
        let buttons: Set = [
            "AXButton", "AXCheckBox", "AXRadioButton", "AXMenuButton", "AXMenuItem", "AXImage", "AXSlider",
        ]
        if subrole == "AXSecureTextField" {
            self = .password
        } else if let role, textRoles.contains(role), editable {
            self = .textField
        } else if secureInput {
            // Secure input is on and nothing says this is an ordinary field. Some apps leave it on all the
            // time, which is why it is not enough by itself.
            self = .password
        } else if let role, buttons.contains(role) {
            self = .noTextField
        } else {
            self = .unknown
        }
    }

    /// What happens to the words.
    public var delivery: Delivery {
        switch self {
        case .textField: .pasteAndRestore
        case .unknown: .pasteAndKeep
        case .noTextField, .password: .copy
        }
    }
}

public enum Delivery: Equatable, Sendable {
    /// Paste, then put the clipboard back as it was.
    case pasteAndRestore
    /// Paste and leave the words on the clipboard, in case nothing took them.
    case pasteAndKeep
    case copy
}
