import AppKit
import Observation
import SwiftUI
import YapperCore

@Observable @MainActor
final class PillModel {
    var content = PillContent()
    /// The height of the notch on the screen the pill is on, or 0.
    var notch: CGFloat = 0
}

/// The black pill and its words.
struct PillView: View {
    let model: PillModel
    let position: Config.Pill.Position

    private static let font = NSFont.systemFont(ofSize: 14)
    private static let white = Color(red: 0.96, green: 0.96, blue: 0.97)
    private static let dim = Color(red: 0.71, green: 0.71, blue: 0.73)

    var body: some View {
        let all = PillContent.lines(of: model.content.text, width: PillLayout.textWidth) {
            ($0 as NSString).size(withAttributes: [.font: Self.font]).width
        }
        let shown = Array(all.suffix(PillContent.maxLines))
        let capped = all.count > shown.count

        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown.indices, id: \.self) { index in
                Text(shown[index]).lineLimit(1).frame(height: PillLayout.lineHeight)
            }
        }
        .font(Font(Self.font))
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
        .padding(.top, PillLayout.padding.top + (position == .top ? model.notch : 0))
        .padding(.bottom, PillLayout.padding.bottom)
        .padding(.horizontal, PillLayout.padding.side)
        .padding(.horizontal, PillLayout.flare)
        .background { PillShape(position: position).fill(.black) }
        .frame(maxHeight: .infinity, alignment: position == .top ? .top : .bottom)
        // The top pill lies over the menu bar and the notch on purpose.
        .ignoresSafeArea()
    }
}

/// At the top, square against the screen's edge and curving out into it. At the bottom, rounded all round.
struct PillShape: Shape {
    let position: Config.Pill.Position

    func path(in rect: CGRect) -> Path {
        let body = rect.insetBy(dx: PillLayout.flare, dy: 0)
        let radius = PillLayout.radius
        if position == .bottom {
            return Path(roundedRect: body, cornerRadius: radius)
        }
        let flare = PillLayout.flare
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
