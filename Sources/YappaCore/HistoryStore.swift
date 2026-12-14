import CryptoKit
import Foundation
import Security

/// One recorded dictation in encrypted history.
public struct HistoryEntry: Codable, Equatable, Sendable {
    public let id: UUID
    public let date: Date
    public let text: String
    public let appType: String
    public let seconds: Double

    public init(
        id: UUID = UUID(), date: Date = .now, text: String, appType: AppType = .other, seconds: Double
    ) {
        self.id = id
        self.date = date
        self.text = text
        self.appType = appType.rawValue
        self.seconds = seconds
    }
}

public struct HistoryError: Error, CustomStringConvertible {
    public let description: String
}

/// Encrypted on-disk store for dictation history (AES-GCM, key in Keychain).
public struct HistoryStore: Sendable {
    public typealias KeyProvider = @Sendable () throws -> SymmetricKey

    public let file: URL
    private let keyProvider: KeyProvider

    public static var defaultFile: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Yappa/history.enc")
    }

    public init(
        file: URL = defaultFile, keyProvider: @escaping KeyProvider = { try KeychainKey.loadOrCreate() }
    ) {
        self.file = file
        self.keyProvider = keyProvider
    }

    public var hasEntries: Bool {
        FileManager.default.fileExists(atPath: file.path)
    }

    /// Appends an entry, prunes expired entries if `retentionDays` is set, and writes encrypted data.
    public func append(_ entry: HistoryEntry, retentionDays: Int? = nil, now: Date = .now) throws {
        var list = (try? entries(retentionDays: retentionDays, now: now)) ?? []
        list.append(entry)
        try save(list)
    }

    /// Reads and decrypts all entries, optionally pruning entries older than `retentionDays`.
    public func entries(retentionDays: Int? = nil, now: Date = .now) throws -> [HistoryEntry] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let sealedData = try Data(contentsOf: file)
        let box = try AES.GCM.SealedBox(combined: sealedData)
        let key = try keyProvider()
        let plaintext = try AES.GCM.open(box, using: key)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let all = try decoder.decode([HistoryEntry].self, from: plaintext)
        guard let days = retentionDays, days > 0 else { return all }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        return all.filter { $0.date >= cutoff }
    }

    /// Exports decrypted entries as pretty-printed JSON.
    public func exportJSON(retentionDays: Int? = nil, now: Date = .now) throws -> Data {
        let list = try entries(retentionDays: retentionDays, now: now)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(list)
    }

    /// Deletes the encrypted history file.
    public func clear() throws {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }

    private func save(_ list: [HistoryEntry]) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let plaintext = try encoder.encode(list)
        let key = try keyProvider()
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else {
            throw HistoryError(description: "Failed to seal history.")
        }
        try combined.write(to: file, options: .atomic)
        try? fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

/// Stores the 256-bit history encryption key in the macOS Keychain.
public enum KeychainKey {
    private static let service = Service.label
    private static let account = "history.key"

    public static func loadOrCreate() throws -> SymmetricKey {
        if let existing = try load() { return existing }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw HistoryError(description: "Keychain error \(status) while saving key.")
        }
        return key
    }

    public static func delete() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }

    private static func load() throws -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else {
            throw HistoryError(description: "Keychain error \(status) while loading key.")
        }
        return SymmetricKey(data: data)
    }
}
