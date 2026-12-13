import ArgumentParser
import YappaCore

struct About: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Show version, license and links.")

    func run() throws { show(YappaCore.About.text) }
}

struct Notices: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Credit the models and libraries Yappa uses.")

    func run() throws { show(YappaCore.Notices.text) }
}
