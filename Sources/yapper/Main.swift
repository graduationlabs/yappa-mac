import ArgumentParser
import Foundation
import YapperCore

@main
enum Main {
    static func main() {
        do {
            var command = try Yapper.parseAsRoot()
            // A bare `yapper` asks for help, which parses as the root command.
            if command is Yapper { throw CleanExit.helpRequest() }
            try command.run()
        } catch {
            exit(showing: error)
        }
    }

    private static func exit(showing error: Error) -> Never {
        let code = Yapper.exitCode(for: error)
        let message = Yapper.fullMessage(for: error)
        if code == .success {
            let terminal = isatty(STDOUT_FILENO) == 1
            print(SignOff.appended(to: message, terminal: terminal))
        } else if !message.isEmpty {
            FileHandle.standardError.write(Data("\(message)\n".utf8))
        }
        Foundation.exit(code.rawValue)
    }
}
