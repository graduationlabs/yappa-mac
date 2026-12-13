import SwiftUI
import YappaCore

/// The pill's colours, breathing up from the bottom of the walkthrough. Each patch fades to nothing inside
/// the window, so that there is never an edge to see.
struct WalkthroughGlow: View {
    let palette: Config.Pill.Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let breath = reduceMotion ? 0.5 : (1 - cos(2 * .pi * time / 4)) / 2
            Canvas { context, size in
                let colors = [Color(hex: palette.gradient.0), Color(hex: palette.gradient.1)]
                for index in 0..<3 {
                    let (shift, stretch) = Glow.patch(index, at: time)
                    let across = 0.45 * size.width * stretch
                    let up = size.height * (0.6 + 0.18 * breath)
                    let color = colors[index % 2]
                    var patch = context
                    patch.translateBy(
                        x: (0.15 + 0.35 * Double(index) + 0.3 * shift) * size.width, y: size.height)
                    patch.scaleBy(x: across / up, y: 1)
                    patch.opacity = palette.strength * (0.42 + 0.25 * breath)
                    patch.fill(
                        Path(ellipseIn: CGRect(x: -up, y: -up, width: 2 * up, height: 2 * up)),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: color, location: 0),
                                .init(color: color.opacity(0.55), location: 0.35),
                                .init(color: color.opacity(0.15), location: 0.7),
                                .init(color: color.opacity(0), location: 1),
                            ]), center: .zero, startRadius: 0, endRadius: up))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
