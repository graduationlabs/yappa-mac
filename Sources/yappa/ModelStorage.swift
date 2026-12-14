import Foundation

/// Where Yappa stores downloaded models on disk.
enum ModelStorage {
    static var root: URL {
        URL.applicationSupportDirectory.appending(path: "yappa/models")
    }

    static var parakeetDirectory: URL {
        root.appending(path: "parakeet")
    }

    static var vadDirectory: URL {
        root.appending(path: "vad")
    }
}
