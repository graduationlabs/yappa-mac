import Foundation
import SQLite3

/// The kind of app a dictation went to. Only this is kept, never the app's name.
public enum AppType: String, CaseIterable, Sendable {
    case browser, email, chat, documents, notes, code, terminal, other

    public init(bundleID: String?) {
        guard let bundleID else {
            self = .other
            return
        }
        if bundleID.hasPrefix("com.jetbrains.") {
            self = .code
        } else {
            self = Self.known.first { $0.value.contains(bundleID) }?.key ?? .other
        }
    }

    private static let known: [AppType: Set<String>] = [
        .browser: [
            "com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox", "com.microsoft.edgemac",
            "com.brave.Browser", "company.thebrowser.Browser", "company.thebrowser.dia",
        ],
        .email: [
            "com.apple.mail", "com.microsoft.Outlook", "com.readdle.smartemail-Mac",
            "com.superhuman.electron",
        ],
        .chat: [
            "com.apple.MobileSMS", "com.tinyspeck.slackmacgap", "com.microsoft.teams2",
            "net.whatsapp.WhatsApp",
            "ru.keepcoder.Telegram", "org.whispersystems.signal-desktop", "com.hnc.Discord", "us.zoom.xos",
            "com.anthropic.claudefordesktop", "com.openai.chat",
        ],
        .documents: [
            "com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint", "com.apple.iWork.Pages",
            "com.apple.iWork.Numbers", "com.apple.iWork.Keynote", "com.apple.TextEdit",
        ],
        .notes: ["com.apple.Notes", "com.apple.reminders", "md.obsidian", "notion.id"],
        .code: [
            "com.microsoft.VSCode", "com.apple.dt.Xcode", "com.todesktop.230313mzl4w4u92", "dev.zed.Zed",
            "com.sublimetext.4",
        ],
        .terminal: [
            "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty",
            "net.kovidgoyal.kitty",
        ],
    ]
}

/// What one dictation adds to the totals. It holds no words, only counts.
public struct StatsEntry: Equatable, Sendable {
    public var app: AppType
    public var words = 0
    public var seconds = 0.0
    public var cancelled = false
    /// Whether the cleanup model was asked, and whether that gave nothing to use.
    public var cleanupRan = false
    public var cleanupFailed = false

    public init(
        app: AppType, words: Int = 0, seconds: Double = 0, cancelled: Bool = false, cleanupRan: Bool = false,
        cleanupFailed: Bool = false
    ) {
        self.app = app
        self.words = words
        self.seconds = seconds
        self.cancelled = cancelled
        self.cleanupRan = cleanupRan
        self.cleanupFailed = cleanupFailed
    }
}

/// The totals of one day, app type and Yappa version.
public struct StatsRow: Equatable, Sendable {
    public var date: String
    public var app: AppType
    public var version: String
    public var dictations: Int
    public var seconds: Double
    public var words: Int
    public var cancelled: Int
    public var cleanupRuns: Int
    public var cleanupFailures: Int

    public init(
        date: String, app: AppType, version: String, dictations: Int, seconds: Double, words: Int,
        cancelled: Int, cleanupRuns: Int, cleanupFailures: Int
    ) {
        self.date = date
        self.app = app
        self.version = version
        self.dictations = dictations
        self.seconds = seconds
        self.words = words
        self.cancelled = cancelled
        self.cleanupRuns = cleanupRuns
        self.cleanupFailures = cleanupFailures
    }
}

public struct StatsError: Error, CustomStringConvertible {
    public let description: String
}

/// Daily totals in an SQLite file that only its owner can read.
public struct StatsStore: Sendable {
    public let file: URL

    public init(file: URL = defaultFile) {
        self.file = file
    }

    public static var defaultFile: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Yappa/stats.sqlite")
    }

    /// The day as it is stored, in local time.
    public static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    public func record(_ entry: StatsEntry, date: Date = .now, version: String = Version.current) throws {
        try create()
        try withDatabase { database in
            let sql = """
                INSERT INTO daily VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
                ON CONFLICT (date, app_type, yappa_version) DO UPDATE SET
                    dictations = dictations + excluded.dictations,
                    seconds_spoken = seconds_spoken + excluded.seconds_spoken,
                    words = words + excluded.words,
                    cancelled = cancelled + excluded.cancelled,
                    cleanup_runs = cleanup_runs + excluded.cleanup_runs,
                    cleanup_failures = cleanup_failures + excluded.cleanup_failures
                """
            let statement = try prepare(sql, in: database)
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            for (index, text) in [Self.day(date), entry.app.rawValue, version].enumerated() {
                sqlite3_bind_text(statement, Int32(index + 1), text, -1, transient)
            }
            // A cancelled dictation counts as that and nothing else.
            sqlite3_bind_int64(statement, 4, entry.cancelled ? 0 : 1)
            sqlite3_bind_double(statement, 5, entry.cancelled ? 0 : entry.seconds)
            sqlite3_bind_int64(statement, 6, entry.cancelled ? 0 : Int64(entry.words))
            sqlite3_bind_int64(statement, 7, entry.cancelled ? 1 : 0)
            sqlite3_bind_int64(statement, 8, entry.cleanupRan ? 1 : 0)
            sqlite3_bind_int64(statement, 9, entry.cleanupFailed ? 1 : 0)
            guard sqlite3_step(statement) == SQLITE_DONE else { throw failure(database) }
        }
    }

    /// The stored totals from `day` on, oldest first. Nothing has been recorded if there is no file.
    public func rows(since day: String? = nil) throws -> [StatsRow] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try withDatabase { database in
            let statement = try prepare(
                "SELECT * FROM daily WHERE date >= ? ORDER BY date, app_type", in: database)
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            sqlite3_bind_text(statement, 1, day ?? "", -1, transient)
            var rows: [StatsRow] = []
            var result = sqlite3_step(statement)
            while result == SQLITE_ROW {
                let text = { (column: Int32) in String(cString: sqlite3_column_text(statement, column)) }
                let number = { (column: Int32) in Int(sqlite3_column_int64(statement, column)) }
                rows.append(
                    StatsRow(
                        date: text(0), app: AppType(rawValue: text(1)) ?? .other, version: text(2),
                        dictations: number(3), seconds: sqlite3_column_double(statement, 4),
                        words: number(5), cancelled: number(6), cleanupRuns: number(7),
                        cleanupFailures: number(8)))
                result = sqlite3_step(statement)
            }
            guard result == SQLITE_DONE else { throw failure(database) }
            return rows
        }
    }

    public func clear() throws {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }

    private func create() throws -> Bool {
        let files = FileManager.default
        guard !files.fileExists(atPath: file.path) else { return false }
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Made before SQLite opens it, so that it is never readable by others.
        guard files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600])
        else { throw StatsError(description: "Cannot create \(file.path)") }
        return true
    }

    private func withDatabase<T>(_ body: (OpaquePointer) throws -> T) throws -> T {
        let isNew = try create()
        var handle: OpaquePointer?
        let result = sqlite3_open(file.path, &handle)
        defer { sqlite3_close(handle) }
        guard result == SQLITE_OK, let database = handle else {
            throw StatsError(description: "Cannot open \(file.path)")
        }
        sqlite3_busy_timeout(database, 1_000)
        if isNew {
            let table = """
                CREATE TABLE IF NOT EXISTS daily (
                    date TEXT NOT NULL, app_type TEXT NOT NULL, yappa_version TEXT NOT NULL,
                    dictations INTEGER NOT NULL, seconds_spoken REAL NOT NULL, words INTEGER NOT NULL,
                    cancelled INTEGER NOT NULL, cleanup_runs INTEGER NOT NULL, cleanup_failures INTEGER NOT NULL,
                    PRIMARY KEY (date, app_type, yappa_version))
                """
            guard sqlite3_exec(database, table, nil, nil, nil) == SQLITE_OK else { throw failure(database) }
        }
        return try body(database)
    }

    private func prepare(_ sql: String, in database: OpaquePointer) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw failure(database)
        }
        return statement
    }

    private func failure(_ database: OpaquePointer) -> StatsError {
        StatsError(description: "Stats database: \(String(cString: sqlite3_errmsg(database)))")
    }
}
