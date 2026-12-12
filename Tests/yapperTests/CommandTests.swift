import ArgumentParser
import Foundation
import Testing
import YapperCore

@testable import yapper

private let commands = [
    "setup", "start", "stop", "status", "doctor", "disable",
    "shortcut", "words", "history", "stats", "about",
]
private let signOff = "graduation labs."

@Test func helpListsEveryCommand() {
    let help = Yapper.help(for: Yapper.self, terminal: false)
    for command in commands {
        #expect(help.contains("\n  \(command) "), "\(command) is missing from help")
    }
    let listed = Yapper.configuration.subcommands.filter { $0.configuration.shouldDisplay }
    #expect(listed.count == commands.count)
}

@Test func unknownCommandFails() {
    #expect(throws: (any Error).self) { try Yapper.parseAsRoot(["dance"]) }
}

@Test func everyHelpPageEndsWithTheSignOff() {
    for command in [Yapper.self] + Yapper.configuration.subcommands {
        let help = Yapper.help(for: command, terminal: true)
        #expect(help.contains(" production, ") && help.hasSuffix("."), "\(command) has no sign-off")
        #expect(help.contains(signOff))
    }
}

@Test func bracketsAreDimmed() {
    let date = Date(timeIntervalSince1970: 1_800_000_000)  // in 2027
    let text = SignOff.appended(to: "text\n", terminal: true, date: date)
    #expect(text == "text\n\na \u{1B}[2m[\u{1B}[0mgraduation labs.\u{1B}[2m]\u{1B}[0m production, 2027.")
}

@Test func pipedOutputHasNoSignOffOrColour() {
    #expect(SignOff.appended(to: "text", terminal: false) == "text")
}
