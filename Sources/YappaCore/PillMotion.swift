import CoreGraphics

/// How the pill opens, from 0 (gone) to 1 (open). Closing runs it backwards. At the top it grows out of
/// the notch and stays attached; at the bottom it opens from a line.
public enum PillMotion {
    public static let duration = 0.42

    public struct Frame: Equatable, Sendable {
        public var width: CGFloat
        /// At the top this includes the part behind the notch.
        public var height: CGFloat
        public var wordsOpacity: Double

        public init(width: CGFloat, height: CGFloat, wordsOpacity: Double) {
            self.width = width
            self.height = height
            self.wordsOpacity = wordsOpacity
        }
    }

    /// `body` is the height of the open pill below the notch. `notch` is the notch's size on this screen,
    /// which is zero where there is none.
    public static func frame(
        _ position: Config.Pill.Position, at progress: Double, body: CGFloat, notch: CGSize,
        width: CGFloat = PillLayout.width
    ) -> Frame {
        switch position {
        case .top:
            let start = notch.width > 0 ? notch.width : 60
            return Frame(
                // Never narrower than the notch it hangs from.
                width: mix(start, max(width, notch.width), overshoot(part(progress, 0, 0.75))),
                height: mix(notch.height, notch.height + body, easeOut(part(progress, 0, 0.6))),
                wordsOpacity: part(progress, 0.5, 0.85))
        case .bottom, .floating:
            return Frame(
                width: mix(120, width, easeOut(part(progress, 0, 0.7))),
                height: mix(3, body, easeOut(part(progress, 0.12, 0.75))),
                wordsOpacity: part(progress, 0.55, 0.9))
        }
    }

    /// How far `progress` is through the stretch from `start` to `end`, from 0 to 1.
    private static func part(_ progress: Double, _ start: Double, _ end: Double) -> Double {
        min(max((progress - start) / (end - start), 0), 1)
    }

    private static func easeOut(_ x: Double) -> Double {
        1 - pow(1 - x, 3)
    }

    /// Goes a little past the end and settles back.
    private static func overshoot(_ x: Double) -> Double {
        1 + 2.1 * pow(x - 1, 3) + 1.1 * pow(x - 1, 2)
    }

    private static func mix(_ from: CGFloat, _ to: CGFloat, _ amount: Double) -> CGFloat {
        from + (to - from) * amount
    }
}
