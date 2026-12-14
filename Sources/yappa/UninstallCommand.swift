import ArgumentParser
import Foundation
import YappaCore

struct Uninstall: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Remove downloaded models, configuration, and app data."
    )

    @Flag(name: .shortAndLong, help: "Skip the confirmation prompt.")
    var yes = false

    func run() throws {
        if !yes {
            print("This will stop Yappa and delete all downloaded models, configuration, and stats.")
            print("Continue? [y/N] ", terminator: "")
            let answer = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard answer == "y" || answer == "yes" else {
                print("Cancelled.")
                return
            }
        }

        try? Disable().run()
        let removed = try UninstallCleanup.removeAll()
        if removed.isEmpty {
            print("No Yappa data found.")
        } else {
            print("Removed:")
            for url in removed {
                print("  \(url.path)")
            }
        }
        print("You can now move Yappa.app to the Trash.")
    }
}
