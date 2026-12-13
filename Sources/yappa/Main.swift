import ArgumentParser
import Foundation
import YappaCore

@main
enum Main {
    static func main() {
        do {
            // Opening Yappa.app from Finder, with no terminal behind it, starts the service.
            if CommandLine.arguments.count == 1 && Bundle.main.bundlePath.hasSuffix(".app")
                && isatty(STDOUT_FILENO) == 0
            {
                try Start().run()
                return
            }
            var command = try Yappa.parseAsRoot()
            // A bare `yappa` asks for help, which parses as the root command.
            if command is Yappa { throw CleanExit.helpRequest() }
            try command.run()
        } catch {
            exit(showing: error)
        }
    }

    private static func exit(showing error: Error) -> Never {
        let code = Yappa.exitCode(for: error)
        let message = Yappa.fullMessage(for: error)
        if code == .success {
            let terminal = isatty(STDOUT_FILENO) == 1
            print(SignOff.appended(to: message, terminal: terminal))
        } else if !message.isEmpty {
            FileHandle.standardError.write(Data("\(message)\n".utf8))
        }
        Foundation.exit(code.rawValue)
    }
}
