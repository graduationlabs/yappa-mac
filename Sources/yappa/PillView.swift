import AppKit
import Observation
import SwiftUI
import YappaCore

@Observable @MainActor
final class PillModel {
    var content = PillContent()
    /// The size of the notch on the screen the pill is on, or zero.
    var notch = CGSize.zero
    /// How far the pill has opened, from 0 to 1.
    var progress = 0.0
    /// The height of the words and the room around them.
    var height = PillLayout.height(lines: 1)
    /// How high the glow is, following the voice.
    var level = Glow.still
    /// Whether nothing may move.
    var still = false

    static let font = NSFont.systemFont(ofSize: 14)

    var lines: [String] {
        PillContent.lines(of: content.text, width: PillLayout.textWidth) {
            ($0 as NSString).size(withAttributes: [.font: Self.font]).width
        }
    }
}

struct PillView: View {
    let model: PillModel
    let position: Config.Pill.Position
    let palette: Config.Pill.Palette

    var body: some View {
        PillBody(
            model: model, position: position, palette: palette, progress: model.progress, height: model.height
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: position == .top ? .top : .bottom)
        // The top pill lies over the menu bar and the notch on purpose.
        .ignoresSafeArea()
    }
}

/// The black pill and its words, at one moment of opening or growing.
private struct PillBody: View, Animatable {
    let model: PillModel
    let position: Config.Pill.Position
    let palette: Config.Pill.Palette
    var progress: Double
    var height: CGFloat

    nonisolated var animatableData: AnimatablePair<Double, CGFloat> {
        get { AnimatablePair(progress, height) }
        set { (progress, height) = (newValue.first, newValue.second) }
    }

    private static let white = Color(red: 0.96, green: 0.96, blue: 0.97)
    private static let dim = Color(red: 0.71, green: 0.71, blue: 0.73)

    var body: some View {
        let notch = position == .top ? model.notch : .zero
        let frame = PillMotion.frame(position, at: progress, body: height, notch: notch)
        let size = CGSize(width: frame.width + 2 * PillLayout.flare, height: frame.height)
        let shape = PillShape(position: position)

        shape.fill(.black)
            .frame(width: size.width, height: size.height)
            // The glow arrives with the words. It is not there at all while the pill is closed.
            .overlay(alignment: .bottom) {
                if frame.wordsOpacity > 0 {
                    GlowView(
                        palette: palette, level: model.still ? Glow.still : model.level, still: model.still
                    )
                    .frame(width: frame.width)
                    .opacity(frame.wordsOpacity)
                }
            }
            // The words keep their place and size while the pill moves around them.
            .overlay(alignment: position == .top ? .top : .bottom) {
                words
                    .opacity(frame.wordsOpacity)
                    .padding(.top, position == .top ? PillLayout.padding.top + notch.height : 0)
                    .padding(.bottom, position == .bottom ? PillLayout.padding.bottom : 0)
                    .fixedSize()
            }
            .clipShape(shape)
    }

    private var words: some View {
        let all = model.lines
        let shown = Array(all.suffix(PillContent.maxLines))
        let capped = all.count > shown.count

        return VStack(alignment: .leading, spacing: 0) {
            ForEach(shown.indices, id: \.self) { index in
                Text(shown[index]).lineLimit(1).frame(height: PillLayout.lineHeight)
            }
        }
        .font(Font(PillModel.font))
        .foregroundStyle(model.content.words.isEmpty ? Self.dim : Self.white)
        .frame(width: PillLayout.textWidth, alignment: .leading)
        // Once the oldest words have moved up, the top line fades to say there was more.
        .mask(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(capped ? 0 : 1), location: 0),
                    .init(color: .black, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: PillLayout.lineHeight * 1.25)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(alignment: .bottom) {
                Color.black.padding(.top, PillLayout.lineHeight * 1.25)
            }
        }
        // New words appear at once; only the pill's size is animated.
        .transaction { $0.animation = nil }
    }
}

/// At the top, square against the screen's edge and curving out into it. At the bottom, rounded all round.
struct PillShape: Shape {
    let position: Config.Pill.Position

    func path(in rect: CGRect) -> Path {
        let body = rect.insetBy(dx: PillLayout.flare, dy: 0)
        // A pill that is only a line has no room for its full corners.
        let radius = min(PillLayout.radius, rect.height / 2)
        if position == .bottom {
            return Path(roundedRect: body, cornerRadius: radius)
        }
        let flare = min(PillLayout.flare, rect.height - radius)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: body.minX, y: rect.minY + flare), control: CGPoint(x: body.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: body.minX, y: rect.maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: body.minX + radius, y: rect.maxY), control: CGPoint(x: body.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: body.maxX - radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: body.maxX, y: rect.maxY - radius), control: CGPoint(x: body.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: body.maxX, y: rect.minY + flare))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: body.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}
