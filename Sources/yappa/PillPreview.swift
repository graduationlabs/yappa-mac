import SwiftUI
import YappaCore

/// The pill's position and colour, chosen from moving previews and swatches.
struct PillChoices: View {
    let model: MenuModel

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 10) {
                card(.top, "Top", "From the notch")
                card(.bottom, "Bottom", "Above the edge")
                card(.floating, "Floating", "Under your text cursor")
            }
            HStack(spacing: 12) {
                Text("Pill Transparency")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Slider(value: model.binding(\.pill.glassOpacity), in: 0...1)
            }
            HStack(spacing: 22) {
                swatch(.glBlue, "[gl.] blue")
                swatch(.pastelBlue, "Pastel Blue")
                swatch(.pastelOchre, "Pastel Ochre")
                swatch(.pastelSienna, "Pastel Sienna")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func card(_ position: Config.Pill.Position, _ name: String, _ caption: String) -> some View {
        let chosen = model.config.pill.position == position
        return Button {
            model.set(\.pill.position, to: position)
        } label: {
            VStack(spacing: 6) {
                PillPreview(position: position, palette: model.config.pill.color)
                    .accessibilityHidden(true)
                Text(name).font(.system(size: 13, weight: .semibold))
                Text(caption).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(8)
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(chosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: 2)
            }
            .contentShape(.rect(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private func swatch(_ palette: Config.Pill.Palette, _ name: String) -> some View {
        let chosen = model.config.pill.color == palette
        let (first, second) = palette.gradient
        return Button {
            model.set(\.pill.color, to: palette)
        } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: first), Color(hex: second)], startPoint: .topLeading,
                            endPoint: .bottomTrailing)
                    )
                    .frame(width: 30, height: 30)
                    .padding(3)
                    .overlay { Circle().strokeBorder(chosen ? Color.primary : .clear, lineWidth: 2) }
                Text(name).font(.system(size: 11))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A small screen on which the pill opens, listens and closes, over and over. The shape, the glow and the
/// opening motion are the real pill's.
struct PillPreview: View {
    let position: Config.Pill.Position
    let palette: Config.Pill.Palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let screen = CGSize(width: 140, height: 96)
    private static let scale: CGFloat = 0.4
    private static let width: CGFloat = 250
    private static let notch = CGSize(width: 100, height: 22)
    static let loop = 4.5

    /// How far open the pill is at this point of the loop: opening, listening, closing, gone.
    static func progress(at time: TimeInterval) -> Double {
        let phase = time.truncatingRemainder(dividingBy: loop)
        let closing = 3.4
        if phase < closing { return min(phase / PillMotion.duration, 1) }
        return max(1 - (phase - closing) / PillMotion.duration, 0)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            drawing(progress: reduceMotion ? 1 : Self.progress(at: time), at: time)
        }
        .frame(width: Self.screen.width, height: Self.screen.height)
        .background(Color(hex: 0x3A4666))
        .clipShape(.rect(cornerRadius: 9))
    }

    private func drawing(progress: Double, at time: TimeInterval) -> some View {
        ZStack(alignment: position == .top ? .top : .bottom) {
            Color.clear
            if position == .floating { textBeingWritten }
            if position == .top {
                UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4).fill(.black)
                    .frame(width: Self.notch.width * Self.scale, height: Self.notch.height * Self.scale)
            }
            placed(pill(progress: progress, at: time))
        }
    }

    @ViewBuilder
    private func placed(_ pill: some View) -> some View {
        let screen = Self.screen
        switch position {
        case .top:
            pill.scaleEffect(Self.scale, anchor: .top).frame(
                width: screen.width, height: screen.height, alignment: .top)
        case .bottom:
            pill.scaleEffect(Self.scale, anchor: .bottom)
                .frame(width: screen.width, height: screen.height, alignment: .bottom)
                .offset(y: -6)
        case .floating:
            pill.scaleEffect(Self.scale, anchor: .top)
                .frame(width: screen.width, height: screen.height, alignment: .top)
                .offset(x: 6, y: 34)
        }
    }

    private func pill(progress: Double, at time: TimeInterval) -> some View {
        let frame = PillMotion.frame(
            position, at: progress, body: PillLayout.height(lines: 1),
            notch: position == .top ? Self.notch : .zero, width: Self.width)
        let shape = PillShape(position: position)
        // Rises and falls as a voice would.
        let level = Glow.resting + (1 - Glow.resting) * abs(sin(time * 5) * sin(time * 1.7))

        return shape.fill(.black)
            .frame(width: frame.width + 2 * PillLayout.flare, height: frame.height)
            .overlay(alignment: .bottom) {
                GlowView(palette: palette, level: level, still: reduceMotion)
                    .frame(width: frame.width)
                    .opacity(frame.wordsOpacity)
            }
            // Stands for the words.
            .overlay(alignment: .bottomLeading) {
                Capsule().fill(.white.opacity(0.85))
                    .frame(width: Self.width * 0.55, height: 9)
                    .padding(.leading, PillLayout.padding.side + PillLayout.flare)
                    .padding(.bottom, 18)
                    .opacity(frame.wordsOpacity)
            }
            .clipShape(shape)
            // At the top it closes back into the notch; elsewhere it is gone when closed.
            .opacity(position == .top || progress > 0 ? 1 : 0)
    }

    private var textBeingWritten: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Capsule().fill(.white.opacity(0.35)).frame(width: 90, height: 4).offset(x: 14, y: 14)
            Capsule().fill(.white.opacity(0.35)).frame(width: 30, height: 4).offset(x: 14, y: 24)
            Rectangle().fill(.white).frame(width: 1.5, height: 10).offset(x: 48, y: 21)
        }
    }
}

extension Color {
    /// From 0xRRGGBB.
    init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
