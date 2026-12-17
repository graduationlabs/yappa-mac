import Foundation
import Testing
import YappaCore

private let root = URL(filePath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func file(_ name: String) throws -> String {
    try String(contentsOf: root.appending(path: name), encoding: .utf8)
}

private struct Resolved: Decodable {
    struct Pin: Decodable { let location: String }
    let pins: [Pin]
}

@Test func everyPackageHasANotice() throws {
    let resolved = try JSONDecoder().decode(Resolved.self, from: Data(file("Package.resolved").utf8))
    #expect(!resolved.pins.isEmpty)
    let links = Set(Notices.all.map { $0.link.lowercased() })
    for pin in resolved.pins {
        let location = pin.location.replacingOccurrences(of: ".git", with: "").lowercased()
        #expect(links.contains(location), "\(pin.location) has no notice")
    }
}

@Test func everyNoticeHasAnAuthorALicenseAndALink() {
    for notice in Notices.all {
        #expect(!notice.name.isEmpty && !notice.author.isEmpty && !notice.license.isEmpty)
        #expect(notice.link.hasPrefix("https://"), "\(notice.name) has no link")
        for part in [notice.name, notice.author, notice.license, notice.link] {
            #expect(Notices.text.contains(part))
        }
    }
}

@Test func noticesFileHasEveryNotice() throws {
    let text = try file("NOTICES.md")
    for notice in Notices.all {
        #expect(text.contains(notice.link), "\(notice.name) is not in NOTICES.md")
    }
}

@Test func noticesEndWithALinkToTheFullText() {
    #expect(
        Notices.text.hasSuffix("https://github.com/graduationlabs/yappa-mac/blob/main/NOTICES.md"))
}

@Test func aboutShowsVersionLicenseAndLinks() {
    for part in [
        Version.current, "MIT", "https://github.com/graduationlabs/yappa-mac",
        "https://graduationlabs.co",
    ] {
        #expect(About.text.contains(part))
    }
}

@Test func aboutAndNoticesHaveTheSignOffOnlyInATerminal() {
    for text in [About.text, Notices.text] {
        #expect(SignOff.appended(to: text, terminal: true).contains("graduation labs."))
        #expect(SignOff.appended(to: text, terminal: false) == text)
    }
}

@Test func privacyTextCoversLocalOnlyAndWarranty() {
    for part in [
        "Privacy", "no telemetry", "Hugging Face", "https://graduationlabs.co/datenschutz",
        "THE SOFTWARE IS PROVIDED \"AS IS\"", "WITHOUT WARRANTY OF ANY KIND", "MIT License",
    ] {
        #expect(About.privacyText.contains(part))
    }
}
