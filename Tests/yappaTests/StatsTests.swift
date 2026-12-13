import Foundation
import Testing
import YappaCore

/// A stats file of its own, removed afterwards.
private func withStore(_ body: (StatsStore) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "yappa-stats-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(StatsStore(file: folder.appending(path: "stats.sqlite")))
}

@Test func dictationsAddUpByDayAndApp() throws {
    try withStore { store in
        let day = Date(timeIntervalSince1970: 1_800_000_000)
        try store.record(StatsEntry(app: .chat, words: 10, seconds: 4), date: day)
        try store.record(StatsEntry(app: .chat, words: 5, seconds: 2), date: day)
        try store.record(StatsEntry(app: .chat, words: 99, seconds: 9, cancelled: true), date: day)
        try store.record(StatsEntry(app: .code, words: 1, seconds: 1), date: day)
        let rows = try store.rows()
        #expect(rows.map(\.app) == [.chat, .code])
        #expect(rows[0].dictations == 2)
        #expect(rows[0].words == 15)
        #expect(rows[0].seconds == 6)
        #expect(rows[0].cancelled == 1)
        #expect(try store.rows(since: "9999-01-01").isEmpty)
    }
}

@Test func onlyTheOwnerCanReadTheFileAndClearRemovesIt() throws {
    try withStore { store in
        #expect(try store.rows().isEmpty)
        try store.clear()
        try store.record(StatsEntry(app: .other, words: 1, seconds: 1))
        let permissions = try FileManager.default.attributesOfItem(atPath: store.file.path)[.posixPermissions]
        #expect(permissions as? Int == 0o600)
        try store.clear()
        #expect(!FileManager.default.fileExists(atPath: store.file.path))
    }
}

@Test func timeSavedIsTypingTimeLessSpeakingTime() {
    let row = StatsRow(
        date: "2026-12-13", app: .email, version: "1", dictations: 2, seconds: 60, words: 104,
        cancelled: 1, cleanupRuns: 0, cleanupFailures: 0)
    let report = StatsReport(rows: [row], typingWPM: 52)
    #expect(report.typingSeconds == 120)
    #expect(report.savedSeconds == 60)
    #expect(report.spokenWPM == 104)
    #expect(StatsReport(rows: [row], typingWPM: 1_000).savedSeconds == 0)
    #expect(StatsReport.duration(3_900) == "1 h 5 min")
    let plain = report.text(title: "Stats", color: false)
    #expect(plain.contains("Time saved   1 min"))
    #expect(plain.contains("email"))
    #expect(!plain.contains("\u{1B}"))
    #expect(report.text(title: "Stats", color: true).contains("\u{1B}[38;2"))
}

private let apps: [(String?, AppType)] = [
    ("com.apple.mail", .email), ("com.jetbrains.pycharm", .code), ("com.example.unknown", .other),
    (nil, .other),
]

@Test(arguments: apps)
func appsAreSortedIntoTypes(bundleID: String?, type: AppType) {
    #expect(AppType(bundleID: bundleID) == type)
}

@MainActor @Test func aDictationIsRecordedAsCountsOnly() async throws {
    let rig = try Rig()
    rig.tap()
    rig.tap()
    await rig.done()
    #expect(rig.recorded.count == 1)
    #expect(rig.recorded.first?.app == .email)
    #expect(rig.recorded.first?.words == 3)
    #expect(rig.recorded.first?.cancelled == false)
}

@MainActor @Test func escIsRecordedAsCancelledAndNoSpeechTextNotAtAll() async throws {
    let cancelled = try Rig()
    cancelled.tap()
    cancelled.escape()
    await cancelled.done()
    #expect(cancelled.recorded == [StatsEntry(app: .email, cancelled: true)])

    let empty = try Rig(hears: "")
    empty.tap()
    empty.tap()
    await empty.done()
    #expect(empty.recorded.isEmpty)
}
