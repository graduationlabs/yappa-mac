import Foundation
import Testing

private func needsTests(_ file: String) throws -> Bool {
    let root = URL(filePath: #filePath).appending(path: "../../..").standardized
    let process = Process()
    process.executableURL = root.appending(path: "scripts/needs-tests.sh")
    let input = Pipe()
    process.standardInput = input
    try process.run()
    input.fileHandleForWriting.write(Data("\(file)\n".utf8))
    try input.fileHandleForWriting.close()
    process.waitUntilExit()
    return process.terminationStatus == 0
}

@Test(arguments: ["Sources/yapper/Main.swift", "Tests/yapperTests/A.swift", "Package.swift", "Makefile"])
func codeChangesRunTheTests(file: String) throws {
    #expect(try needsTests(file))
}

@Test(arguments: ["README.md", "docs/design.md", "LICENSE", "CHANGELOG.md", ".github/workflows/release.yml"])
func otherChangesSkipTheTests(file: String) throws {
    #expect(try !needsTests(file))
}
