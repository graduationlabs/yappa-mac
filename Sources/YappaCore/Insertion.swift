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
    public init(role: String?, subrole: String?, editable: Bool, secureInput: Bool, app: String? = nil) {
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
        } else if app == "com.apple.finder" || role.map(buttons.contains) == true {
            // Finder takes a paste without a text box too, and makes a file of it.
            self = .noTextField
        } else {
            self = .unknown
        }
    }

    /// Whether to try pasting. Otherwise the words are only copied.
    public var takesPaste: Bool {
        self == .textField || self == .unknown
    }
}
