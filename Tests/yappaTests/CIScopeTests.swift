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

@Test(arguments: ["Sources/yappa/Main.swift", "Tests/yappaTests/A.swift", "Package.swift", "Makefile"])
func codeChangesRunTheTests(file: String) throws {
    #expect(try needsTests(file))
}

@Test(arguments: ["README.md", "docs/design.md", "LICENSE", "CHANGELOG.md", ".github/workflows/release.yml"])
func otherChangesSkipTheTests(file: String) throws {
    #expect(try !needsTests(file))
}

private struct ReleasePleaseConfig: Decodable {
    struct Package: Decodable {
        let extraFiles: [String]

        enum CodingKeys: String, CodingKey {
            case extraFiles = "extra-files"
        }
    }

    let prerelease: Bool?
    let prereleaseType: String?
    let packages: [String: Package]

    enum CodingKeys: String, CodingKey {
        case prerelease
        case prereleaseType = "prerelease-type"
        case packages
    }
}

@Test func releasePleaseConfigsMatchChannels() throws {
    let root = URL(filePath: #filePath).appending(path: "../../..").standardized
    let decoder = JSONDecoder()

    let stable = try decoder.decode(
        ReleasePleaseConfig.self, from: Data(contentsOf: root.appending(path: "release-please-config.json")))
    let beta = try decoder.decode(
        ReleasePleaseConfig.self,
        from: Data(contentsOf: root.appending(path: "release-please-beta-config.json")))

    #expect(stable.prerelease != true)
    #expect(beta.prerelease == true)
    #expect(beta.prereleaseType == "beta")
    #expect(stable.packages["."]?.extraFiles == ["Sources/YappaCore/Version.swift"])
    #expect(beta.packages["."]?.extraFiles == ["Sources/YappaCore/Version.swift"])
}

@Test func releaseWorkflowUsesXcode27AndChecksSDK() throws {
    let root = URL(filePath: #filePath).appending(path: "../../..").standardized
    let workflow = try String(
        contentsOf: root.appending(path: ".github/workflows/release.yml"), encoding: .utf8)

    #expect(workflow.contains("runs-on: xcode-27"))
    #expect(!workflow.contains("runs-on: macos-26"))
    #expect(workflow.contains("vtool -show-build .build/Yappa.app/Contents/MacOS/yappa"))
    #expect(workflow.contains("com.apple.security.device.audio-input"))
}

@Test func signingUsesAudioInputEntitlement() throws {
    let root = URL(filePath: #filePath).appending(path: "../../..").standardized
    let entitlementsData = try Data(contentsOf: root.appending(path: "Sources/yappa/Yappa.entitlements"))
    let plist = try #require(
        try PropertyListSerialization.propertyList(from: entitlementsData, format: nil) as? [String: Any])
    #expect(plist["com.apple.security.device.audio-input"] as? Bool == true)

    let signScript = try String(contentsOf: root.appending(path: "scripts/sign.sh"), encoding: .utf8)
    #expect(signScript.contains("--entitlements"))
    #expect(signScript.contains("Yappa.entitlements"))
}
