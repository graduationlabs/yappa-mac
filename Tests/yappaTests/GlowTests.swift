import Testing
import YappaCore

@Test func theGlowFollowsHowLoudTheVoiceIs() {
    let silence = [Float](repeating: 0, count: 480)
    let quiet = [Float](repeating: 0.03, count: 480)
    let loud = [Float](repeating: 0.5, count: 480)
    #expect(Glow.level(of: []) == Glow.resting)
    #expect(Glow.level(of: silence) == Glow.resting)
    #expect(Glow.level(of: quiet) > Glow.resting && Glow.level(of: quiet) < 1)
    #expect(Glow.level(of: loud) == 1)
}

@Test func theGlowRisesFasterThanItSettles() {
    let up = Glow.follow(0.5, toward: 1) - 0.5
    let down = 1 - Glow.follow(1, toward: 0.5)
    #expect(up > down && down > 0)
}

@Test(arguments: 0..<3)
func eachPatchDriftsBackAndForth(index: Int) {
    let places = (0...200).map { Glow.patch(index, at: Double($0) / 10) }
    #expect(places.allSatisfy { (-0.2001...0.3201).contains($0.shift) })
    #expect(places.allSatisfy { (0.8999...1.2001).contains($0.stretch) })
    #expect(places.map(\.shift).max()! - places.map(\.shift).min()! > 0.5)
}

@Test func theColorsMatchTheDesign() {
    typealias Palette = Config.Pill.Palette
    #expect(Palette.allCases.map(\.strength) == [0.6, 0.5, 0.35, 0.4])
    #expect(Palette.allCases.map { $0.gradient.0 } == [0x3B5998, 0x9DB5F2, 0xF2DFB4, 0xF2C6B2])
    #expect(Palette.allCases.map { $0.gradient.1 } == [0x5C7FD6, 0x6F92E6, 0xE6C68C, 0xE2A88F])
}
