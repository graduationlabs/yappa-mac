import Foundation

/// Puts the `yappa` command on the path, as a link to the program inside the app.
public enum CommandInstall {
    public struct Taken: Error, CustomStringConvertible {
        public let path: String
        public var description: String { "\(path) is something else, so it was left as it is" }
    }

    /// The folders to use, best first. The last one needs no rights and is made if it is missing.
    public static func folders(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        [
            URL(filePath: "/usr/local/bin"), URL(filePath: "/opt/homebrew/bin"),
            home.appending(path: ".local/bin"),
        ]
    }

    /// Where the command is already installed for this program, if anywhere.
    public static func installed(executable: String, folders: [URL] = folders()) -> URL? {
        folders.map { $0.appending(path: "yappa") }.first {
            (try? FileManager.default.destinationOfSymbolicLink(atPath: $0.path)) == executable
        }
    }

    @discardableResult
    public static func install(executable: String, folders: [URL] = folders()) throws -> URL {
        let files = FileManager.default
        let folder = folders.first { files.isWritableFile(atPath: $0.path) } ?? folders[folders.count - 1]
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let link = folder.appending(path: "yappa")
        let target = try? files.destinationOfSymbolicLink(atPath: link.path)
        if let target {
            // A link left by another copy of Yappa is replaced.
            guard target == executable || target.hasSuffix("/Yappa.app/Contents/MacOS/yappa") else {
                throw Taken(path: link.path)
            }
            try files.removeItem(at: link)
        } else if files.fileExists(atPath: link.path) {
            throw Taken(path: link.path)
        }
        try files.createSymbolicLink(atPath: link.path, withDestinationPath: executable)
        return link
    }
}
