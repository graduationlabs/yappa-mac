import AppKit
import YappaCore

/// Plays Yappa's sounds on whatever the Mac is playing through, at its volume.
@MainActor
final class Speaker {
    /// Made once, so that a sound starts without delay.
    let sounds = Dictionary(uniqueKeysWithValues: Sound.allCases.map { ($0, NSSound(data: $0.wav)) })

    func play(_ sound: Sound) {
        guard let player = sounds[sound] ?? nil else { return }
        player.stop()  // A sound that is still playing starts again.
        player.play()
    }
}
