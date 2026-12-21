import Foundation
import Testing

@testable import YappaCore

@Suite("UninstallCleanup")
struct UninstallCleanupTests {
    @Test func removesAllTargetsAndSkipsMissingOnes() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appending(path: "yappa-uninstall-\(UUID().uuidString)")
        let home = temp.appending(path: "home")
        let appSupport = home.appending(path: "Library/Application Support")
        defer { try? fm.removeItem(at: temp) }

        let modelsDir = appSupport.appending(path: "yappa/models")
        let configDir = home.appending(path: ".config/yappa")
        let logFile = home.appending(path: "Library/Logs/yappa.log")
        try fm.createDirectory(at: modelsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: configDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: modelsDir.appending(path: "dummy.bin"))
        try Data("cfg".utf8).write(to: configDir.appending(path: "config.yaml"))
        try Data("log".utf8).write(to: logFile)

        let removed = try UninstallCleanup.removeAll(home: home, appSupport: appSupport)

        #expect(removed.count == 3)
        #expect(!fm.fileExists(atPath: appSupport.appending(path: "yappa").path))
        #expect(!fm.fileExists(atPath: configDir.path))
        #expect(!fm.fileExists(atPath: logFile.path))
    }

    @Test func clearsWalkthroughShownInUserDefaults() throws {
        let suiteName = "yappa-uninstall-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.set(true, forKey: "walkthrough.shown")
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appending(path: "yappa-ud-\(UUID().uuidString)")
        let home = temp.appending(path: "home")
        let appSupport = home.appending(path: "Library/Application Support")
        defer { try? fm.removeItem(at: temp) }

        _ = try UninstallCleanup.removeAll(home: home, appSupport: appSupport, defaults: defaults)

        #expect(defaults.bool(forKey: "walkthrough.shown") == false)
    }
}
