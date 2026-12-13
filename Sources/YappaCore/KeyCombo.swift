/// A modifier that is held together with another key. Either side of the keyboard counts.
public enum Modifier: String, CaseIterable, Sendable {
    case control, option, shift, command
}

/// The dictation shortcut: one key, with any modifiers held. The key may itself be a modifier on its own.
public struct KeyCombo: Equatable, Sendable {
    public var modifiers: Set<Modifier>
    /// The macOS virtual key code.
    public var code: Int

    public init(modifiers: Set<Modifier> = [], code: Int) {
        self.modifiers = modifiers
        self.code = code
    }

    /// Keys that are modifiers, told apart by side.
    public static let modifierKeys: [String: Int] = [
        "left_command": 55, "right_command": 54, "left_option": 58, "right_option": 61,
        "left_control": 59, "right_control": 62, "left_shift": 56, "right_shift": 60, "fn": 63,
    ]

    private static let functionKeys: [String: Int] = [
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97, "f7": 98, "f8": 100, "f9": 101,
        "f10": 109, "f11": 103, "f12": 111, "f13": 105, "f14": 107, "f15": 113, "f16": 106, "f17": 64,
        "f18": 79, "f19": 80, "f20": 90,
    ]

    private static let otherKeys: [String: Int] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12,
        "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23,
        "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33,
        "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43,
        "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "escape": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
    ]

    private static let allKeys = otherKeys.merging(functionKeys) { a, _ in a }
        .merging(modifierKeys) { a, _ in a }

    /// The key code for a key name such as `c` or `space`.
    public static func code(for name: String) -> Int? {
        allKeys[name.lowercased()]
    }

    public var isModifierKey: Bool { Self.modifierKeys.values.contains(code) }

    /// Reads text such as `right_option`, `control+space` or `f13`.
    public init(_ text: String) throws {
        var parts = text.lowercased().split(separator: "+", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        let name = parts.removeLast()
        guard let code = Self.code(for: name) else {
            throw ConfigError(description: "'\(name)' is not a known key")
        }
        var modifiers: Set<Modifier> = []
        for part in parts {
            guard let modifier = Modifier(rawValue: part) else {
                throw ConfigError(description: "'\(part)' is not one of: control, option, shift, command")
            }
            modifiers.insert(modifier)
        }
        self.init(modifiers: modifiers, code: code)
        let alone = isModifierKey || Self.functionKeys.values.contains(code)
        if modifiers.isEmpty && !alone {
            throw ConfigError(description: "'\(name)' needs a modifier, or you could no longer type it")
        }
        if isModifierKey && !modifiers.isEmpty {
            throw ConfigError(description: "a combination must end in a key that is not a modifier")
        }
    }

    /// The text that `init(_:)` reads back.
    public var text: String {
        let name = Self.allKeys.first { $0.value == code }?.key ?? "?"
        return (Modifier.allCases.filter(modifiers.contains).map(\.rawValue) + [name]).joined(separator: "+")
    }

    /// The name of the macOS shortcut this usually belongs to, if it is a familiar one.
    public var familiarUse: String? {
        let names = [
            "command+space": "Spotlight", "option+command+space": "Finder search",
            "control+space": "switching input language", "control+command+space": "the emoji picker",
            "control+up": "Mission Control", "control+down": "application windows",
            "control+left": "moving between desktops", "control+right": "moving between desktops",
        ]
        return names[text]
    }
}
