import Foundation
import Yams

/// A setting that takes one of a fixed set of words.
public protocol Choice: RawRepresentable<String>, CaseIterable, Codable, Sendable {}

extension Choice {
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let value = Self(rawValue: raw) else {
            let options = Self.allCases.map(\.rawValue).joined(separator: ", ")
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "'\(raw)' is not one of: \(options)"))
        }
        self = value
    }
}

public struct ConfigError: Error, Equatable, CustomStringConvertible {
    public let description: String
}

/// The settings in the YAML config file. The defaults are the ones in docs/design.md.
public struct Config: Codable, Equatable, Sendable {
    public struct Shortcut: Codable, Equatable, Sendable {
        public enum Mode: String, Choice { case hold, tap, auto }

        public var key = "right_option"
        /// Start only on the second of two quick presses. For a modifier key on its own.
        public var pressTwice = false
        public var mode = Mode.auto
        /// Seconds of silence that end a dictation. 0 turns this off.
        public var silenceTimeout = 7
        public var cleanupKey = "c"
        public var reviewKey = "r"
        /// Puts the last dictation in again.
        public var pasteLastKey = "control+command+v"
        /// Adds the selected word to the name dictionary.
        public var addWordKey = "control+command+w"

        enum CodingKeys: String, CodingKey {
            case key, mode
            case pressTwice = "press_twice"
            case silenceTimeout = "silence_timeout"
            case cleanupKey = "cleanup_key"
            case reviewKey = "review_key"
            case pasteLastKey = "paste_last_key"
            case addWordKey = "add_word_key"
        }

        public var canPressTwice: Bool { (try? KeyCombo(key))?.isModifierKey == true }

        /// `pressTwice` is kept, unused, while the key is not one that can be pressed twice.
        public var startsOnSecondPress: Bool { pressTwice && canPressTwice }
    }

    public struct Speech: Codable, Equatable, Sendable {
        public enum Model: String, Choice { case parakeet, apple }

        public var model = Model.parakeet
    }

    public struct Cleanup: Codable, Equatable, Sendable {
        public enum Model: String, Choice {
            case apple
            case s1Mini = "s1-mini"
        }
        public enum Style: String, Choice { case light, polished }

        public var enabled = false
        public var model = Model.s1Mini
        public var style = Style.polished
        public var formatting = true
    }

    public struct Pill: Codable, Equatable, Sendable {
        public enum Position: String, Choice { case top, bottom, floating }
        /// The colours of the glow.
        public enum Palette: String, Choice {
            case pastelGreen = "pastel-green"
            case pastelBlue = "pastel-blue"
            case pastelOchre = "pastel-ochre"
            case pastelSienna = "pastel-sienna"
        }

        public var position = Position.top
        public var glassOpacity = 0.0
        public var color = Palette.pastelGreen

        enum CodingKeys: String, CodingKey {
            case position, color
            case glassOpacity = "glass_opacity"
        }
    }

    public struct History: Codable, Equatable, Sendable {
        public var enabled = false
        /// 0 keeps everything.
        public var keepDays = 30

        enum CodingKeys: String, CodingKey {
            case enabled
            case keepDays = "keep_days"
        }
    }

    public struct Stats: Codable, Equatable, Sendable {
        public var enabled = true
        public var typingWPM = 52

        enum CodingKeys: String, CodingKey {
            case enabled
            case typingWPM = "typing_wpm"
        }
    }

    /// The app itself, apart from dictation.
    public struct App: Codable, Equatable, Sendable {
        public var startAtLogin = true

        enum CodingKeys: String, CodingKey {
            case startAtLogin = "start_at_login"
        }
    }

    public var app = App()
    public var shortcut = Shortcut()
    public var speech = Speech()
    public var cleanup = Cleanup()
    public var review = false
    /// The start, finish and alert sounds.
    public var sounds = true
    /// Spoken numbers written as digits, in the languages `Numbers.languages` names.
    public var numbers = true
    public var pill = Pill()
    public var history = History()
    public var stats = Stats()

    public init() {}

    public static var defaultFile: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".config/yappa/config.yaml")
    }

    /// Reads YAML. Settings that are left out keep their defaults; unknown ones are errors, so that a
    /// typing mistake never silently does nothing.
    public init(yaml: String) throws {
        let user: Any?
        do {
            user = try Yams.load(yaml: yaml)
        } catch {
            throw ConfigError(description: "The config is not valid YAML: \(error)")
        }
        let defaults = try Yams.load(yaml: Config().yaml()) as? [String: Any] ?? [:]
        let merged = try Self.merge(user, over: defaults, path: [])
        do {
            self = try YAMLDecoder().decode(Config.self, from: Yams.dump(object: merged))
        } catch let error as DecodingError {
            throw ConfigError(description: Self.describe(error))
        }
        try validate()
    }

    public func yaml() throws -> String {
        try YAMLEncoder().encode(self)
    }

    /// A missing file means every setting has its default.
    public static func load(from file: URL = defaultFile) throws -> Config {
        guard FileManager.default.fileExists(atPath: file.path) else { return Config() }
        return try Config(yaml: String(contentsOf: file, encoding: .utf8))
    }

    public func save(to file: URL = defaultFile) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try yaml().write(to: file, atomically: true, encoding: .utf8)
    }

    private static func merge(_ user: Any?, over defaults: [String: Any], path: [String]) throws -> [String:
        Any]
    {
        guard let user, !(user is NSNull) else { return defaults }
        guard let user = user as? [String: Any] else {
            let name = path.isEmpty ? "The config" : "'\(path.joined(separator: "."))'"
            throw ConfigError(description: "\(name) must hold settings")
        }
        var result = defaults
        for (key, value) in user {
            let keyPath = path + [key]
            guard let fallback = defaults[key] else {
                throw ConfigError(description: "Unknown setting '\(keyPath.joined(separator: "."))'")
            }
            if let section = fallback as? [String: Any] {
                result[key] = try merge(value, over: section, path: keyPath)
            } else if !(value is NSNull) {
                result[key] = value
            }
        }
        return result
    }

    private func validate() throws {
        let dictation = try KeyCombo(shortcut.key)
        let pasteLast = try KeyCombo(shortcut.pasteLastKey)
        guard !pasteLast.isModifierKey else {
            throw ConfigError(description: "'shortcut.paste_last_key' cannot be a modifier on its own")
        }
        guard pasteLast != dictation else {
            throw ConfigError(description: "'shortcut.paste_last_key' is already the dictation shortcut")
        }
        let addWord = try KeyCombo(shortcut.addWordKey)
        guard !addWord.isModifierKey else {
            throw ConfigError(description: "'shortcut.add_word_key' cannot be a modifier on its own")
        }
        guard addWord != dictation, addWord != pasteLast else {
            throw ConfigError(description: "'shortcut.add_word_key' is already another shortcut")
        }
        for name in [shortcut.cleanupKey, shortcut.reviewKey] where KeyCombo.code(for: name) == nil {
            throw ConfigError(description: "'\(name)' is not a known key")
        }
        let checks = [
            (shortcut.silenceTimeout >= 0, "'shortcut.silence_timeout' must be 0 or more"),
            (history.keepDays >= 0, "'history.keep_days' must be 0 or more"),
            (stats.typingWPM > 0, "'stats.typing_wpm' must be more than 0"),
        ]
        if let failed = checks.first(where: { !$0.0 }) {
            throw ConfigError(description: failed.1)
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let found), .valueNotFound(_, let found), .keyNotFound(_, let found),
            .dataCorrupted(let found):
            context = found
        @unknown default:
            return "The config has an invalid value"
        }
        let path = context.codingPath.map(\.stringValue).joined(separator: ".")
        return "Invalid value for '\(path)': \(context.debugDescription)"
    }
}
