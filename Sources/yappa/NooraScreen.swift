import Foundation
import Noora
import YappaCore

/// The setup's questions, drawn by Noora.
struct NooraScreen: SetupScreen {
    /// Graduation Labs blue, lightened to read on a dark terminal.
    private static let theme = Theme(
        primary: "7B9BE8", secondary: "4A66B0", muted: "8A8A93", accent: "E09A7A", danger: "FF6961",
        success: "6CC17A", info: "7B9BE8", selectedRowText: "FFFFFF", selectedRowBackground: "4A66B0")

    private let noora = Noora(theme: NooraScreen.theme)

    private struct Option: Equatable, CustomStringConvertible {
        let index: Int
        let description: String
    }

    func welcome() {
        noora.info(.alert("Set up Yappa", takeaways: ["Return keeps what you have. Ctrl+C leaves."]))
    }

    func finished(_ config: Config) {
        noora.success(
            .alert(
                "Yappa is set up and running",
                takeaways: [
                    "It lives in the menu bar.",
                    "Press \(config.shortcut.key)\(config.shortcut.startsOnSecondPress ? " twice" : "") anywhere and talk.",
                ]))
    }

    func pick(_ title: String, _ question: String, note: String?, options: [String], current: Int) -> Int {
        // Noora starts on the first option, so the current one goes there.
        var list = options.enumerated().map { Option(index: $0.offset, description: $0.element) }
        list.insert(list.remove(at: current), at: 0)
        return noora.singleChoicePrompt(
            title: "\(title)", question: "\(question)", options: list,
            description: note.map { "\($0)" }, filterMode: .disabled, autoselectSingleChoice: false
        ).index
    }

    func confirm(_ title: String, _ question: String, note: String?, current: Bool) -> Bool {
        noora.yesOrNoChoicePrompt(
            title: "\(title)", question: "\(question)", defaultAnswer: current,
            description: note.map { "\($0)" })
    }

    func ask(
        _ title: String, _ question: String, note: String?, current: String,
        problem: @escaping (String) -> String?
    ) -> String {
        while true {
            let answer = noora.textPrompt(
                title: "\(title)", prompt: "\(question)", description: note.map { "\($0)" },
                defaultValue: current)
            guard let error = problem(answer) else { return answer }
            warn(error)
        }
    }

    func tell(_ message: String) {
        noora.passthrough("  \(message)\n")
    }

    func warn(_ message: String) {
        noora.warning(.alert("\(message)"))
    }

    func wait(_ message: String, done: String, seconds: Double, until ready: @escaping () -> Bool) -> Bool {
        struct TimedOut: Error {}
        // Noora's spinner is asynchronous and this command is not.
        nonisolated(unsafe) let ready = ready
        nonisolated(unsafe) let noora = noora
        nonisolated(unsafe) var became = false
        let finished = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                try await noora.progressStep(
                    message: message, successMessage: done, errorMessage: "Not yet: \(message)",
                    showSpinner: true
                ) { _ in
                    let end = Date(timeIntervalSinceNow: seconds)
                    while !ready() {
                        if Date.now > end { throw TimedOut() }
                        try await Task.sleep(for: .milliseconds(500))
                    }
                }
                became = true
            } catch {}
            finished.signal()
        }
        finished.wait()
        return became
    }

    func swatch(_ color: UInt32) -> String {
        "\u{1B}[38;2;\(color >> 16 & 0xFF);\(color >> 8 & 0xFF);\(color & 0xFF)m██\u{1B}[39m "
    }
}
