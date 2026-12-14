import Foundation
import Testing

@testable import YappaCore

@Suite("LogRotation")
struct LogRotationTests {
    @Test func rotatesLogWhenOverCap() throws {
        let fm = FileManager.default
        let home = fm.temporaryDirectory.appending(path: "yappa-log-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: home) }

        let service = Service(home: home)
        try fm.createDirectory(
            at: service.logFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(repeating: 65, count: 100).write(to: service.logFile)

        service.rotateLogIfNeeded(maxBytes: 50)

        #expect(!fm.fileExists(atPath: service.logFile.path))
        #expect(fm.fileExists(atPath: service.logFile.appendingPathExtension("1").path))
    }
}
