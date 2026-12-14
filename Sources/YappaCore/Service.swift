import Foundation

/// What the running service writes down for `yappa status`.
public struct ServiceReport: Codable, Equatable, Sendable {
    public var pid: Int32
    public var microphone: Bool
    public var accessibility: Bool

    public init(pid: Int32, microphone: Bool, accessibility: Bool) {
        self.pid = pid
        self.microphone = microphone
        self.accessibility = accessibility
    }
}

/// The result of one `launchctl` call.
public struct LaunchctlResult: Sendable {
    public var code: Int32
    public var output: String

    public init(code: Int32, output: String) {
        self.code = code
        self.output = output
    }
}

/// The launchd agent that runs Yappa in the background and starts it at login.
public struct Service {
    public static let label = "co.graduationlabs.yappa"

    public enum State: Equatable, Sendable {
        case stopped
        /// Loaded by launchd, but with no running process yet.
        case notResponding
        case running(pid: Int32, report: ServiceReport?)
    }

    private let home: URL
    private let userID: uid_t
    private let launchctl: ([String]) throws -> LaunchctlResult

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        userID: uid_t = getuid(),
        launchctl: @escaping ([String]) throws -> LaunchctlResult = Service.runLaunchctl
    ) {
        self.home = home
        self.userID = userID
        self.launchctl = launchctl
    }

    public var agentFile: URL { home.appending(path: "Library/LaunchAgents/\(Self.label).plist") }
    public var logFile: URL { home.appending(path: "Library/Logs/yappa.log") }
    public var reportFile: URL { home.appending(path: "Library/Application Support/Yappa/status.json") }

    /// Rotates `yappa.log` to `yappa.log.1` when it exceeds `maxBytes` (default 5 MB).
    public func rotateLogIfNeeded(maxBytes: Int = 5 * 1024 * 1024) {
        let fm = FileManager.default
        guard
            let attrs = try? fm.attributesOfItem(atPath: logFile.path),
            let size = attrs[.size] as? Int,
            size > maxBytes
        else { return }
        let backup = logFile.appendingPathExtension("1")
        try? fm.removeItem(at: backup)
        try? fm.moveItem(at: logFile, to: backup)
    }

    /// Where the agent file goes when Yappa is not to start at login: launchd does not look there.
    private var manualFile: URL { home.appending(path: "Library/Application Support/Yappa/agent.plist") }
    private var domain: String { "gui/\(userID)" }
    private var target: String { "\(domain)/\(Self.label)" }

    public func agentPlist(executable: String) throws -> Data {
        let plist: [String: Any] = [
            "Label": Self.label,
            // Login Items then shows the app's name and icon for the background service.
            "AssociatedBundleIdentifiers": [Self.label],
            "ProgramArguments": [executable, "run"],
            "RunAtLoad": true,
            // Restart after a crash, but stay down after a clean exit.
            "KeepAlive": ["SuccessfulExit": false],
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua",
            "StandardOutPath": logFile.path,
            "StandardErrorPath": logFile.path,
        ]
        return try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
    }

    /// Installs the agent and starts it, restarting it if it is already loaded.
    public func start(executable: String, atLogin: Bool = true) throws {
        try FileManager.default.createDirectory(
            at: logFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try setStartsAtLogin(atLogin, executable: executable)
        let file = atLogin ? agentFile : manualFile
        if !atLogin { try write(agent: executable, to: file) }
        // Reload, so that a changed agent file takes effect.
        if try isLoaded() {
            try unload()
        }
        try require(["bootstrap", domain, file.path])
    }

    /// Takes effect at the next login. A running service is left as it is.
    public func setStartsAtLogin(_ on: Bool, executable: String) throws {
        if on {
            try write(agent: executable, to: agentFile)
        } else if FileManager.default.fileExists(atPath: agentFile.path) {
            try FileManager.default.removeItem(at: agentFile)
        }
    }

    private func write(agent executable: String, to file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try agentPlist(executable: executable).write(to: file, options: .atomic)
    }

    /// Stops the service until the next login. Returns false if it was not running.
    public func stop() throws -> Bool {
        guard try isLoaded() else { return false }
        try unload()
        return true
    }

    /// Stops the service and removes it from login. The program and config are kept.
    public func disable() throws {
        _ = try stop()
        for file in [agentFile, manualFile, reportFile]
        where FileManager.default.fileExists(atPath: file.path) {
            try FileManager.default.removeItem(at: file)
        }
    }

    public func state() throws -> State {
        let result = try launchctl(["print", target])
        guard result.code == 0 else { return .stopped }
        guard let match = result.output.firstMatch(of: /(?m)^\s*pid = (\d+)$/), let pid = Int32(match.1)
        else {
            return .notResponding
        }
        // A report left by an earlier process says nothing about this one.
        let report = (try? Data(contentsOf: reportFile))
            .flatMap { try? JSONDecoder().decode(ServiceReport.self, from: $0) }
        return .running(pid: pid, report: report?.pid == pid ? report : nil)
    }

    public func write(_ report: ServiceReport) throws {
        try FileManager.default.createDirectory(
            at: reportFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(report).write(to: reportFile, options: .atomic)
    }

    /// The text of `yappa status`.
    public func describe(_ state: State) -> String {
        let login = FileManager.default.fileExists(atPath: agentFile.path) ? "yes" : "no"
        var lines: [String]
        switch state {
        case .stopped:
            lines = ["Yappa is stopped. Run `yappa start`."]
        case .notResponding:
            lines = ["Yappa is loaded but not running. See \(logFile.path)."]
        case .running(let pid, nil):
            lines = ["Yappa is running (process \(pid)). Permissions are not reported yet."]
        case .running(let pid, let report?):
            lines = [
                "Yappa is running (process \(pid)).",
                "Microphone:     \(report.microphone ? "granted" : "missing")",
                "Accessibility:  \(report.accessibility ? "granted" : "missing")",
            ]
            if !report.microphone || !report.accessibility {
                lines.append("Grant missing permissions in System Settings, under Privacy & Security.")
            }
        }
        lines.append("Starts at login: \(login)")
        return lines.joined(separator: "\n")
    }

    private func isLoaded() throws -> Bool {
        try launchctl(["print", target]).code == 0
    }

    private func unload() throws {
        try require(["bootout", target])
        // launchd unloads in the background; wait, so that a following start does not fail.
        for _ in 0..<50 where try isLoaded() {
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private func require(_ arguments: [String]) throws {
        let result = try launchctl(arguments)
        guard result.code == 0 else {
            throw ServiceError(
                description: "launchctl \(arguments[0]) failed (\(result.code)): \(result.output)")
        }
    }

    public static func runLaunchctl(_ arguments: [String]) throws -> LaunchctlResult {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/launchctl")
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return LaunchctlResult(
            code: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
}

public struct ServiceError: Error, CustomStringConvertible {
    public let description: String

    public init(description: String) {
        self.description = description
    }
}
