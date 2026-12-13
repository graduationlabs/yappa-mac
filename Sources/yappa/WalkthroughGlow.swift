import SwiftUI
import YappaCore

/// The pill's colours, rising from the bottom of the walkthrough. It is one even wash, which fades to nothing
/// inside the window. The whole of it swells and settles, while its colours drift sideways.
struct WalkthroughGlow: View {
    let palette: Config.Pill.Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Seconds for one pulse.
    private static let pulse = 3.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Wash(
                palette: palette,
                breath: reduceMotion ? 0.5 : (1 - cos(2 * .pi * time / Self.pulse)) / 2,
                drift: (time / 14).truncatingRemainder(dividingBy: 1))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// One moment of it: `breath` from 0, at its lowest, to 1.
    struct Wash: View {
        let palette: Config.Pill.Palette
        let breath: Double
        let drift: Double

        var body: some View {
            let first = Color(hex: palette.gradient.0)
            let second = Color(hex: palette.gradient.1)
            // Two widths of colour sliding by one, so that the loop has no jump.
            LinearGradient(
                colors: [first, second, first, second, first],
                startPoint: UnitPoint(x: drift * 2 - 2, y: 0.5), endPoint: UnitPoint(x: drift * 2 + 2, y: 0.5)
            )
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.1),
                        .init(color: .black.opacity(0.08), location: 0.35),
                        .init(color: .black.opacity(0.22), location: 0.55),
                        .init(color: .black.opacity(0.45), location: 0.75),
                        .init(color: .black.opacity(0.75), location: 0.9),
                        .init(color: .black, location: 1),
                    ], startPoint: .top, endPoint: .bottom
                )
                .scaleEffect(y: 0.7 + 0.3 * breath, anchor: .bottom)
            }
            .opacity(palette.strength * (0.28 + 0.42 * breath))
        }
    }
}
