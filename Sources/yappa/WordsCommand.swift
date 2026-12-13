import ArgumentParser
import YappaCore

struct Words: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Manage the name dictionary.", subcommands: [Add.self, List.self, Remove.self],
        defaultSubcommand: List.self)

    struct Add: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Add a name or term.")

        @Argument(help: "Spelled the way you want it.") var spelled: String
        @Option(help: "How Yappa tends to write it, to be replaced.") var heard: String?

        func run() throws {
            var names = try NameDictionary.load()
            names.add(spelled, heard: heard)
            try names.save()
            show("Added \(spelled).")
        }
    }

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Show the dictionary.")

        func run() throws {
            let lines = try NameDictionary.load().entries.map { entry in
                entry.heard.map { "\(entry.spelled)  (heard as \($0))" } ?? entry.spelled
            }
            show(lines.isEmpty ? "The dictionary is empty." : lines.joined(separator: "\n"))
        }
    }

    struct Remove: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Remove a name or term.")

        @Argument var spelled: String

        func run() throws {
            var names = try NameDictionary.load()
            guard names.remove(spelled) else {
                throw ValidationError("\(spelled) is not in the dictionary.")
            }
            try names.save()
            show("Removed \(spelled).")
        }
    }
}
