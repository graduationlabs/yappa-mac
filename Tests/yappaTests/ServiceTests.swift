import Foundation
import Testing
import YappaCore

/// Stands in for launchd, so that no test touches the real one.
private final class FakeLaunchd {
    var loaded = false
    var pid: Int32? = 42
    var calls: [String] = []

    func run(_ arguments: [String]) -> LaunchctlResult {
        calls.append(arguments[0])
        switch arguments[0] {
        case "bootstrap": loaded = true
        case "bootout": loaded = false
        default: break
        }
        let found = arguments[0] != "print" || loaded
        return LaunchctlResult(code: found ? 0 : 113, output: pid.map { "\tpid = \($0)\n" } ?? "")
    }
}

private func withService(_ body: (Service, FakeLaunchd) throws -> Void) throws {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let launchd = FakeLaunchd()
    try body(Service(home: home, userID: 501, launchctl: launchd.run), launchd)
}

@Test func agentFileRunsTheServiceAtLogin() throws {
    try withService { service, _ in
        let data = try service.agentPlist(executable: "/opt/yappa")
        let plist = try #require(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["Label"] as? String == "co.graduationlabs.yappa")
        #expect(plist["ProgramArguments"] as? [String] == ["/opt/yappa", "run"])
        #expect(plist["RunAtLoad"] as? Bool == true)
        #expect(plist["KeepAlive"] as? [String: Bool] == ["SuccessfulExit": false])
        #expect(plist["StandardErrorPath"] as? String == service.logFile.path)
    }
}

@Test func startStopAndDisable() throws {
    try withService { service, launchd in
        let files = FileManager.default
        let wasRunning = try service.stop()
        #expect(!wasRunning)

        try service.start(executable: "/opt/yappa")
        #expect(launchd.loaded)
        #expect(files.fileExists(atPath: service.agentFile.path))

        launchd.calls = []
        try service.start(executable: "/opt/yappa")
        #expect(launchd.calls.contains("bootout"), "a second start reloads")
        #expect(launchd.loaded)

        let stopped = try service.stop()
        #expect(stopped)
        #expect(files.fileExists(atPath: service.agentFile.path), "still starts at next login")

        try service.start(executable: "/opt/yappa")
        try service.disable()
        #expect(!launchd.loaded)
        #expect(!files.fileExists(atPath: service.agentFile.path))
    }
}

@Test func statusWhenStoppedOrNotResponding() throws {
    try withService { service, launchd in
        let stopped = try service.state()
        #expect(stopped == .stopped)
        #expect(service.describe(.stopped).contains("stopped"))
        #expect(service.describe(.stopped).contains("Starts at login: no"))

        launchd.loaded = true
        launchd.pid = nil
        let waiting = try service.state()
        #expect(waiting == .notResponding)
        #expect(service.describe(.notResponding).contains("not running"))
    }
}

@Test func statusShowsPermissions() throws {
    try withService { service, launchd in
        try service.start(executable: "/opt/yappa")
        let report = ServiceReport(pid: 42, microphone: true, accessibility: false)
        try service.write(report)
        let state = try service.state()
        #expect(state == .running(pid: 42, report: report))

        let text = service.describe(state)
        #expect(text.contains("Microphone:     granted"))
        #expect(text.contains("Accessibility:  missing"))
        #expect(text.contains("Grant missing permissions"))
        #expect(text.contains("Starts at login: yes"))

        let granted = ServiceReport(pid: 42, microphone: true, accessibility: true)
        #expect(!service.describe(.running(pid: 42, report: granted)).contains("Grant missing"))

        launchd.pid = 43
        let newer = try service.state()
        #expect(newer == .running(pid: 43, report: nil), "an old report is ignored")
    }
}

@Test func withoutStartAtLoginTheAgentIsNotWhereLaunchdLooks() throws {
    try withService { service, launchd in
        let files = FileManager.default
        try service.start(executable: "/opt/yappa", atLogin: false)
        #expect(launchd.loaded)
        #expect(!files.fileExists(atPath: service.agentFile.path))

        try service.setStartsAtLogin(true, executable: "/opt/yappa")
        #expect(files.fileExists(atPath: service.agentFile.path))
        try service.setStartsAtLogin(false, executable: "/opt/yappa")
        #expect(!files.fileExists(atPath: service.agentFile.path))
        #expect(launchd.loaded, "the running service is left alone")
    }
}
