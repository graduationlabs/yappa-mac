import Foundation
import Testing
import YappaCore

@Test func emptyFileGivesTheDefaults() throws {
    for yaml in ["", "# only a comment\n", "shortcut:\n"] {
        #expect(try Config(yaml: yaml) == Config())
    }
}

@Test func defaultsMatchTheDesign() {
    let config = Config()
    #expect(config.shortcut.key == "right_option")
    #expect(config.shortcut.mode == .auto)
    #expect(config.shortcut.silenceTimeout == 7)
    #expect(config.speech.model == .parakeet)
    #expect(!config.cleanup.enabled)
    #expect(config.cleanup.model == .s1Mini)
    #expect(config.cleanup.style == .polished)
    #expect(!config.review)
    #expect(config.sounds)
    #expect(config.pill.position == .top)
    #expect(config.pill.color == .pastelGreen)
    #expect(!config.history.enabled)
    #expect(config.history.keepDays == 30)
    #expect(config.stats.enabled)
    #expect(config.stats.typingWPM == 52)
}

@Test func missingValuesKeepTheirDefaults() throws {
    let config = try Config(yaml: "shortcut:\n  mode: hold\nreview: true\n")
    var expected = Config()
    expected.shortcut.mode = .hold
    expected.review = true
    #expect(config == expected)
}

@Test(arguments: [
    ("colour: red", "Unknown setting 'colour'"),
    ("cleanup:\n  stlye: light", "Unknown setting 'cleanup.stlye'"),
    ("cleanup:\n  style: fancy", "not one of: light, polished"),
    ("cleanup:\n  model: gpt", "not one of: apple, s1-mini"),
    ("review: perhaps", "'review'"),
    ("pill:\n  position: left", "not one of: top, bottom"),
    ("pill:\n  color: red", "not one of: pastel-green, pastel-blue, pastel-ochre, pastel-sienna"),
    ("stats:\n  typing_wpm: fast", "'stats.typing_wpm'"),
    ("stats:\n  typing_wpm: 0", "more than 0"),
    ("history:\n  keep_days: -1", "0 or more"),
    ("shortcut: right_option", "'shortcut' must hold settings"),
    ("- a list", "must hold settings"),
    ("shortcut: [", "not valid YAML"),
])
func problemsAreReported(yaml: String, message: String) {
    let error = #expect(throws: ConfigError.self) { try Config(yaml: yaml) }
    #expect(error?.description.contains(message) == true, "\(error?.description ?? "no error")")
}

@Test func writingThenReadingGivesTheSameConfig() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "nested/config.yaml")

    var config = Config()
    config.shortcut.key = "control+space"
    config.shortcut.silenceTimeout = 0
    config.cleanup.style = .light
    config.history.enabled = true
    config.pill.position = .bottom
    config.pill.color = .pastelOchre
    try config.save(to: file)

    #expect(try Config.load(from: file) == config)
}

@Test func missingFileGivesTheDefaults() throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).yaml")
    #expect(try Config.load(from: file) == Config())
}

@Test func theAppSettingsHaveDefaultsAndCanBeSet() throws {
    #expect(Config().app.startAtLogin)
    let config = try Config(yaml: "app:\n  start_at_login: false")
    #expect(!config.app.startAtLogin)
}

@Test func s1MiniCanBeChosen() throws {
    #expect(try Config(yaml: "cleanup:\n  model: s1-mini").cleanup.model == .s1Mini)
}
