import SwiftUI
import YappaCore

/// Soft patches of colour drifting along the bottom edge, with a faint bright line.
struct GlowView: View {
    static let height: CGFloat = 30

    let palette: Config.Pill.Palette
    let level: Double
    /// Whether to hold it motionless.
    let still: Bool
    /// Whether to drift and pulse faster, as during cleanup.
    var quick = false

    var body: some View {
        // The drift is slow, so 30 frames a second is plenty.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate * (quick ? 2 : 1)
            let now = Glow.shape(level: level, pulse: still ? 0.5 : Glow.pulse(at: time))
            Canvas { context, size in
                draw(&context, size, at: time)
            }
            .scaleEffect(y: now.height, anchor: .bottom)
            .opacity(palette.strength * now.brightness)
        }
        .frame(height: Self.height)
    }

    private func draw(_ context: inout GraphicsContext, _ size: CGSize, at time: TimeInterval) {
        let first = color(palette.gradient.0)
        let second = color(palette.gradient.1)
        let width = size.width
        let bottom = size.height

        // A band under the patches, so that the edge is never bare.
        context.drawLayer { layer in
            layer.addFilter(.blur(radius: 10))
            layer.opacity = 0.55
            layer.fill(
                Path(CGRect(x: -0.04 * width, y: bottom - 10, width: 1.08 * width, height: 19)),
                with: .linearGradient(
                    Gradient(colors: [first, second, first]), startPoint: .zero,
                    endPoint: CGPoint(x: width, y: 0)))
        }

        for (index, left) in [-0.14, 0.22, 0.56].enumerated() {
            let (shift, stretch) = Glow.patch(index, at: time)
            let patch = 0.6 * width
            let middle = left * width + patch / 2 + shift * patch
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 12))
                layer.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: middle - patch * stretch / 2, y: bottom - 11, width: patch * stretch,
                            height: 29)),
                    with: .color(index == 1 ? second : first))
            }
        }

        // The line's colours travel to the right, one full width every second and a half.
        let start = width * ((time / 1.5).truncatingRemainder(dividingBy: 1) - 1)
        context.drawLayer { layer in
            layer.opacity = 0.35
            layer.fill(
                Path(CGRect(x: 10, y: bottom - 1.5, width: width - 20, height: 1.5)),
                with: .linearGradient(
                    Gradient(colors: [.clear, first, second, .clear, first, second, .clear]),
                    startPoint: CGPoint(x: start, y: 0), endPoint: CGPoint(x: start + 2 * width, y: 0)))
        }
    }

    private func color(_ hex: UInt32) -> Color {
        Color(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
