import CryptoKit
import Foundation
import Testing

@testable import YappaCore

@Suite("HistoryStore")
struct HistoryStoreTests {
    private func makeStore() -> (HistoryStore, URL) {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appending(path: "yappa-history-\(UUID().uuidString)")
        let file = dir.appending(path: "history.enc")
        let key = SymmetricKey(size: .bits256)
        return (HistoryStore(file: file, keyProvider: { key }), dir)
    }

    @Test func encryptsOnDiskAndRoundTrips() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let secret = "Confidential dictation transcript"
        try store.append(HistoryEntry(text: secret, appType: .other, seconds: 2.5))

        let raw = try Data(contentsOf: store.file)
        #expect(String(data: raw, encoding: .utf8)?.contains(secret) != true)

        let entries = try store.entries()
        #expect(entries.count == 1)
        #expect(entries[0].text == secret)
        #expect(entries[0].appType == AppType.other.rawValue)
    }

    @Test func retentionPrunesOldEntriesAndExportsJSON() throws {
        let (store, dir) = makeStore()
        defer { try? FileManager.default.removeItem(at: dir) }

        let now = Date()
        let old = now.addingTimeInterval(-10 * 86_400)
        try store.append(HistoryEntry(date: old, text: "old", seconds: 1), now: old)
        try store.append(HistoryEntry(date: now, text: "recent", seconds: 2), retentionDays: 7, now: now)

        let json = try store.exportJSON(retentionDays: 7, now: now)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([HistoryEntry].self, from: json)
        #expect(decoded.count == 1)
        #expect(decoded[0].text == "recent")
    }
}
