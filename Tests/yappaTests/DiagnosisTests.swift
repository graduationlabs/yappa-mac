import Testing
import YappaCore

private struct BadConfig: Error, CustomStringConvertible {
    let description = "bad key"
}

private func diagnose(
    config: Result<Config, any Error> = .success(Config()),
    service: Service.State? = .running(
        pid: 1, report: ServiceReport(pid: 1, microphone: true, accessibility: true)),
    system: [KeyCombo] = [],
    speech: Bool = true,
    detector: Bool = true
) -> Diagnosis {
    Diagnosis(
        config: config, configPath: "/c.yaml", service: service, logPath: "/y.log",
        systemShortcuts: system, speechModelDownloaded: { _ in speech }, detectorDownloaded: { detector })
}

private func problems(_ diagnosis: Diagnosis) -> [String] {
    diagnosis.checks.filter { $0.fix != nil }.map(\.text)
}

@Test func everythingPasses() {
    let diagnosis = diagnose()
    #expect(!diagnosis.hasProblems)
    #expect(diagnosis.checks.count == 9)
    #expect(!diagnosis.report.contains("Fix:"))
}

@Test func badConfigIsReportedAndItsChecksAreSkipped() {
    let diagnosis = diagnose(config: .failure(BadConfig()))
    #expect(problems(diagnosis) == ["The config does not load: bad key"])
    #expect(diagnosis.report.contains("Fix: Correct /c.yaml"))
    #expect(!diagnosis.report.contains("shortcut"))
}

@Test(arguments: [(false, true, "Microphone"), (true, false, "Accessibility")])
func missingPermission(microphone: Bool, accessibility: Bool, name: String) {
    let report = ServiceReport(pid: 1, microphone: microphone, accessibility: accessibility)
    let diagnosis = diagnose(service: .running(pid: 1, report: report))
    #expect(problems(diagnosis) == ["\(name) permission is missing"])
    #expect(diagnosis.report.contains("Privacy & Security, \(name)"))
}

@Test(arguments: [Service.State.stopped, .notResponding, nil])
func serviceNotRunning(state: Service.State?) {
    let diagnosis = diagnose(service: state)
    #expect(problems(diagnosis).count == 2)
    #expect(diagnosis.report.contains("permissions could not be checked"))
}

@Test func permissionsNotYetReported() {
    let diagnosis = diagnose(service: .running(pid: 1, report: nil))
    #expect(problems(diagnosis) == ["Microphone and Accessibility permissions could not be checked"])
}

@Test func missingModels() {
    let speech = diagnose(speech: false)
    #expect(problems(speech) == ["The parakeet speech model is not downloaded"])
    #expect(speech.report.contains("Settings"))
    #expect(speech.report.contains("`yappa setup`"))

    let detector = diagnose(detector: false)
    #expect(problems(detector) == ["The speech detection model is not downloaded"])
    #expect(detector.report.contains("Settings"))
    #expect(detector.report.contains("`yappa setup`"))
}

@Test func shortcutsThatMacOSUses() throws {
    var config = Config()
    config.shortcut.key = "command+space"
    let dictation = diagnose(config: .success(config), system: [try KeyCombo("command+space")])
    #expect(problems(dictation) == ["macOS already uses the dictation shortcut command+space for Spotlight"])
    #expect(dictation.report.contains("`yappa shortcut`"))

    let paste = diagnose(system: [try KeyCombo(Config().shortcut.pasteLastKey)])
    #expect(problems(paste).count == 1)
    #expect(paste.report.contains("shortcut.paste_last_key"))
}
