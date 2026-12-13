import SwiftUI
import YappaCore

/// The pill's colours, rising from the bottom of the walkthrough. It is one even wash, which fades to nothing
/// inside the window: only its colours drift sideways and its brightness breathes, both slowly.
struct WalkthroughGlow: View {
    let palette: Config.Pill.Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = reduceMotion ? 0.5 : (1 - cos(2 * .pi * time / 6)) / 2
            let drift = (time / 14).truncatingRemainder(dividingBy: 1)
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
                        .init(color: .clear, location: 0.25),
                        .init(color: .black.opacity(0.08), location: 0.45),
                        .init(color: .black.opacity(0.22), location: 0.62),
                        .init(color: .black.opacity(0.45), location: 0.78),
                        .init(color: .black.opacity(0.75), location: 0.9),
                        .init(color: .black, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
            }
            .opacity(palette.strength * (0.4 + 0.12 * breath))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
