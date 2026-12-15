import Foundation

/// The soft colour along the pill's bottom edge: how bright it is and how it drifts.
public enum Glow {
    /// The level in a pause. It never goes out while listening.
    public static let resting = 0.55
    /// The level before anything is heard, and the one held when nothing may move.
    public static let still = 0.75

    /// How high the glow should be for this much sound, from `resting` to 1.
    public static func level(of samples: [Float]) -> Double {
        guard !samples.isEmpty else { return resting }
        let power = samples.reduce(0) { $0 + Double($1) * Double($1) } / Double(samples.count)
        // A quiet room is around -55 dB. Someone speaking to their Mac is well above -25 dB when close, and
        // somewhat below it when not.
        let loudness = (10 * log10(max(power, 1e-12)) + 55) / 30
        return resting + (1 - resting) * min(max(loudness, 0), 1)
    }

    /// Rises quickly with the voice and settles slowly, so that it does not flicker between words.
    public static func follow(_ level: Double, toward target: Double) -> Double {
        level + (target - level) * (target > level ? 0.5 : 0.12)
    }

    /// The slow breathing on top of the voice: 0 to 1 and back, every 1.8 seconds.
    public static func pulse(at time: TimeInterval) -> Double {
        (1 - cos(2 * .pi * time / 1.8)) / 2
    }

    /// How bright and how tall the glow is at this level and point of the pulse. Brightness is a multiple of
    /// the color's strength, and height of its normal height.
    public static func shape(level: Double, pulse: Double) -> (brightness: Double, height: Double) {
        (level * (0.65 + 0.55 * pulse), 0.65 + 0.35 * level + 0.3 * pulse)
    }

    /// Where one of the three patches of colour is: moved by `shift` of its own width and stretched by
    /// `stretch`. Each goes back and forth at its own pace.
    public static func patch(_ index: Int, at time: TimeInterval) -> (shift: Double, stretch: Double) {
        let (seconds, head) = [(4.6, 0.0), (3.4, 1.3), (5.3, 2.6)][index]
        let along = (1 - cos(.pi * (time + head) / seconds)) / 2
        return (-0.2 + 0.52 * along, 0.9 + 0.3 * along)
    }
}

extension Config.Pill.Palette {
    /// The two colours of the gradient, as 0xRRGGBB.
    public var gradient: (UInt32, UInt32) {
        switch self {
        case .pastelGreen: (0xA3AD78, 0x828C5C)
        case .pastelBlue: (0x9DB5F2, 0x6F92E6)
        case .pastelOchre: (0xF2DFB4, 0xE6C68C)
        case .pastelSienna: (0xEE9672, 0xD36F4C)
        }
    }

    /// How opaque the glow is at its brightest. Paler colours show more on black, so they get less.
    public var strength: Double {
        switch self {
        case .pastelGreen: 0.45
        case .pastelBlue: 0.5
        case .pastelOchre: 0.35
        case .pastelSienna: 0.4
        }
    }
}
