import Foundation
import Testing
import YappaCore

private func inFolder(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try body(folder)
}

@Test func namesCanBeAddedListedAndRemoved() throws {
    try inFolder { folder in
        let file = folder.appending(path: "words.yaml")
        var names = try NameDictionary.load(from: file)
        #expect(names.entries.isEmpty)
        names.add("Yappa", heard: "yapper")
        names.add("Parakeet", heard: "  ")
        names.add("  ")
        try names.save(to: file)
        var read = try NameDictionary.load(from: file)
        #expect(read.entries == [.init("Yappa", heard: "yapper"), .init("Parakeet")])
        let removed = read.remove("yappa")
        #expect(removed)
        #expect(read.entries == [.init("Parakeet")])
        let again = read.remove("yappa")
        #expect(!again)
        read.add("Parakeet", heard: "para keet")
        read.remove(NameDictionary.Entry("Parakeet"))
        #expect(read.entries == [.init("Parakeet", heard: "para keet")])
    }
}

@Test func replacementLeavesPartialWordsAlone() {
    var names = NameDictionary()
    names.add("Yappa", heard: "yapper")
    names.add("GitHub")
    names.add("Aadhi S.", heard: "addy s")
    let text = names.replace(in: "Yapper is on github, not in yappers or githubbing. Ask Addy S today.")
    #expect(text == "Yappa is on GitHub, not in yappers or githubbing. Ask Aadhi S. today.")
}

@Test func installingTheCommandDoesNotOverwriteSomethingElse() throws {
    try inFolder { folder in
        let program = "/Applications/Yappa.app/Contents/MacOS/yappa"
        let link = try CommandInstall.install(executable: program, folders: [folder])
        #expect(CommandInstall.installed(executable: program, folders: [folder]) == link)
        // Another copy of the app takes the link over.
        try CommandInstall.install(executable: "/tmp/Yappa.app/Contents/MacOS/yappa", folders: [folder])

        try FileManager.default.removeItem(at: link)
        try "mine".write(to: link, atomically: true, encoding: .utf8)
        #expect(throws: CommandInstall.Taken.self) {
            try CommandInstall.install(executable: program, folders: [folder])
        }
        let kept = try String(contentsOf: link, encoding: .utf8)
        #expect(kept == "mine")
    }
}
