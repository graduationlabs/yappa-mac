import Foundation

/// Yappa's sounds: soft, low swells that fade to silence. They are made here from a few numbers, so that no
/// audio files have to ship. `welcome` is the start sound's note, drawn out, for the first run.
public enum Sound: CaseIterable, Sendable {
    case start, finish, alert, welcome

    public static let rate = 48_000
    /// The loudest sample, as a share of full scale.
    private static let peak = 0.32

    /// A tone that sounds together with the main one, at `ratio` times its pitch, dying away at `fall`.
    private typealias Overtone = (ratio: Double, amount: Double, fall: Double)

    /// One swell. Times are in milliseconds; `release` is the fade after `length`.
    private var shape:
        (pitch: Double, length: Int, attack: Int, decay: Double, release: Int, overtones: [Overtone])
    {
        let airy: [Overtone] = [(1.5, 0.4, 1), (2, 0.22, 1)]
        // Two pitches close together beat against each other, which sounds like "no".
        let beating: [Overtone] = [(1.06, 0.7, 1), (2, 0.2, 1)]
        return switch self {
        case .start: (196.0, 330, 110, 2.0, 240, airy)
        case .finish: (261.63, 420, 90, 2.5, 260, airy)
        case .alert: (155.56, 380, 80, 2.0, 240, beating)
        case .welcome: (196.0, 900, 450, 1.6, 600, airy)
        }
    }

    /// Mono, at `rate`.
    public var samples: [Int16] {
        let (pitch, length, attack, decay, release, overtones) = shape
        let count = Self.rate * (length + release) / 1000
        let rise = Self.rate * attack / 1000
        let slope = decay * Double(length + release) / Double(length)
        let edge = Double(Self.rate) * 0.012
        var phase = 0.0
        var wave = (0..<count).map { i in
            let x = Double(i) / Double(count)
            phase += pitch / Double(Self.rate)
            var value = sin(2 * .pi * phase)
            for tone in overtones {
                value += tone.amount * sin(2 * .pi * phase * tone.ratio) * exp(-tone.fall * x)
            }
            let envelope =
                min(1, Double(i) / Double(max(rise, 1))) * exp(-slope * x) * min(1, Double(count - i) / edge)
            return value * envelope
        }
        // A smooth fade all the way to silence, so that the sound never seems cut off.
        let fade = Int(Double(Self.rate * release) * 1.4 / 1000)
        for i in 0..<fade {
            wave[count - fade + i] *= 0.5 * (1 + cos(.pi * Double(i) / Double(fade)))
        }
        let top = wave.reduce(0) { max($0, abs($1)) }
        return wave.map { Int16($0 / top * Self.peak * 32767) }
    }

    /// The samples as a WAV file.
    public var wav: Data {
        let samples = samples
        let bytes = UInt32(samples.count * 2)
        var data = Data()
        func text(_ text: String) { data.append(contentsOf: text.utf8) }
        func number<T: FixedWidthInteger>(_ number: T) {
            withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) }
        }
        text("RIFF")
        number(36 + bytes)
        text("WAVE")
        text("fmt ")
        number(UInt32(16))  // the length of this part
        number(UInt16(1))  // uncompressed
        number(UInt16(1))  // one channel
        number(UInt32(Self.rate))
        number(UInt32(Self.rate * 2))  // bytes each second
        number(UInt16(2))  // bytes each sample
        number(UInt16(16))  // bits each sample
        text("data")
        number(bytes)
        for sample in samples { number(sample) }
        return data
    }
}

/// Recording starts when the start sound is over. The microphone picks the sound up, and the speech model
/// writes "Hmm." for it, so what it captures until then is thrown away.
public struct StartSoundWindow: Sendable {
    /// The length of the sound and the time it takes to leave the speakers.
    public static let seconds = 0.75
    /// Samples still to throw away, at the microphone's 16 kHz.
    private var left: Int

    public init(sounds: Bool) {
        left = sounds ? Int(Self.seconds * 16_000) : 0
    }

    /// The part of the next piece of audio that belongs to the dictation.
    public mutating func after(_ samples: [Float]) -> [Float] {
        let dropped = min(left, samples.count)
        left -= dropped
        return Array(samples.dropFirst(dropped))
    }
}
