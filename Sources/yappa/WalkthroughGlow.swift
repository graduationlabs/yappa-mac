import SwiftUI
import YappaCore

/// The pill's colours, filling up from the bottom of the walkthrough once, like a sunrise, as the welcome
/// sound plays. Then it stays still. It fades to nothing inside the window, so that there is never an edge.
struct WalkthroughGlow: View {
    let palette: Config.Pill.Palette
    @State private var risen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// How long the welcome sound lasts.
    private static let sunrise = 1.5

    var body: some View {
        let first = Color(hex: palette.gradient.0)
        let second = Color(hex: palette.gradient.1)
        LinearGradient(colors: [first, second, first], startPoint: .leading, endPoint: .trailing)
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
                .scaleEffect(y: risen || reduceMotion ? 1 : 0.05, anchor: .bottom)
            }
            .opacity(risen || reduceMotion ? palette.strength * 0.65 : 0)
            .onAppear {
                withAnimation(.easeOut(duration: Self.sunrise)) { risen = true }
            }
            // So that it rises again when the walkthrough is shown again.
            .onDisappear { risen = false }
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
