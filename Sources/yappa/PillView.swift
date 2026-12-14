import AppKit
import Observation
import SwiftUI
import YappaCore

@Observable @MainActor
final class PillModel {
    var content = PillContent()
    var palette = Config.Pill.Palette.glBlue
    /// The words being edited in review, and the lines they take.
    var draft = ""
    var draftLines = 1
    var onDraft: @MainActor (String?) -> Void = { _ in }
    var onLines: @MainActor (Int) -> Void = { _ in }
    /// Where this opening is, which for a floating pill can fall back to the bottom.
    var position = Config.Pill.Position.top
    /// Floating: whether the pill hangs below it.
    var below = true
    /// The width of the pill when it shows words.
    var fullWidth = PillLayout.width
    /// The size of the notch on the screen the pill is on, or zero.
    var notch = CGSize.zero
    /// How far the pill has opened, from 0 to 1.
    var progress = 0.0
    /// The height of the words and the room around them.
    var height = PillLayout.height(lines: 1)
    /// How high the glow is, following the voice.
    var level = Glow.still
    /// The pill's width, which is less when it only has a short message.
    var width = PillLayout.width
    /// Whether nothing may move.
    var still = false
    /// The keys that switch cleanup and review, as set in the config.
    var shortcut = Config().shortcut {
        didSet { keysWidth = Self.width(of: shortcut) }
    }
    /// The width of the keys' names on the first line.
    private(set) var keysWidth = PillModel.width(of: Config().shortcut)

    static func width(of shortcut: Config.Shortcut) -> CGFloat {
        ceil(NSHostingView(rootView: PillKeys(shortcut: shortcut)).fittingSize.width)
    }

    static let font = NSFont.systemFont(ofSize: 14)

    /// The notch the pill hangs from, or zero.
    var hangsFrom: CGSize { position == .top ? notch : .zero }

    /// Whether the pill grows down from a fixed top edge.
    var hangsDown: Bool { position == .top || (position == .floating && below) }

    var textWidth: CGFloat { fullWidth - 2 * PillLayout.padding.side }

    /// The width each side of the notch needs for a message: its word, or its icon if that is wider.
    static func side(_ message: PillContent.Message) -> CGFloat {
        max(ceil((message.word as NSString).size(withAttributes: [.font: font]).width) + 1, 18)
    }

    /// The room left for the words beside the badge.
    var wordsWidth: CGFloat {
        let badge = content.badge.map { Self.width(of: $0) + 10 }
        let keys = content.showsKeys && content.badge == nil ? keysWidth + 10 : 0
        return textWidth - (badge ?? 0) - keys
    }

    static let smallFont = NSFont.systemFont(ofSize: 11)

    static let badgeFont = NSFont.systemFont(ofSize: 11, weight: .semibold)

    static func width(of badge: PillContent.Badge) -> CGFloat {
        ceil((badge.text as NSString).size(withAttributes: [.font: badgeFont]).width) + 16
    }

    var lines: [String] {
        PillContent.lines(of: content.text, width: wordsWidth) {
            ($0 as NSString).size(withAttributes: [.font: Self.font]).width
        }
    }
}

struct PillView: View {
    let model: PillModel
    var body: some View {
        PillBody(
            model: model, palette: model.palette, progress: model.progress,
            height: model.height,
            width: model.width
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: model.hangsDown ? .top : .bottom)
        // The top pill lies over the menu bar and the notch on purpose.
        .ignoresSafeArea()
    }
}

/// The black pill and its words, at one moment of opening or growing.
private struct PillBody: View, Animatable {
    let model: PillModel
    let palette: Config.Pill.Palette
    var progress: Double
    var height: CGFloat
    var width: CGFloat

    nonisolated var animatableData: AnimatablePair<Double, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(progress, AnimatablePair(height, width)) }
        set { (progress, height, width) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    private static let white = Color(red: 0.96, green: 0.96, blue: 0.97)
    private static let dim = Color(red: 0.71, green: 0.71, blue: 0.73)

    var body: some View {
        let position = model.position
        let notch = model.hangsFrom
        let frame = PillMotion.frame(position, at: progress, body: height, notch: notch, width: width)
        let size = CGSize(width: frame.width + 2 * PillLayout.flare, height: frame.height)
        let shape = PillShape(position: position)

        shape.fill(.black)
            .frame(width: size.width, height: size.height)
            // The glow arrives with the words. It is not there at all while the pill is closed.
            .overlay(alignment: .bottom) {
                if frame.wordsOpacity > 0, model.content.message == nil {
                    GlowView(
                        palette: palette, level: model.still ? Glow.still : model.level, still: model.still
                    )
                    .frame(width: frame.width)
                    .opacity(frame.wordsOpacity)
                    .transition(fade)
                }
            }
            // The words keep their place and size while the pill moves around them.
            .overlay(alignment: model.hangsDown ? .top : .bottom) {
                ZStack(alignment: model.hangsDown ? .top : .bottom) {
                    if let message = model.content.message, notch.width > 0 {
                        NotchMessageView(message: message, notch: notch)
                            .transition(fade)
                    } else if let message = model.content.message {
                        placed(MessageView(message: message), below: notch)
                            .transition(fade)
                    } else if let name = model.content.question {
                        placed(question(name), below: notch)
                            .transition(fade)
                    } else if model.content.isReviewing {
                        placed(review, below: notch)
                            .transition(fade)
                    } else {
                        placed(words, below: notch)
                            .transition(fade)
                    }
                }
                .opacity(frame.wordsOpacity)
                .fixedSize()
            }
            .clipShape(shape)
    }

    private func placed(_ content: some View, below notch: CGSize) -> some View {
        content
            .padding(.top, model.hangsDown ? PillLayout.padding.top + notch.height : 0)
            .padding(.bottom, model.hangsDown ? 0 : PillLayout.padding.bottom)
    }

    /// What was there leaves before the new arrives. With Reduce Motion it changes at once.
    private var fade: AnyTransition {
        if model.still { return .identity }
        return .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.15).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    private var review: some View {
        let shown = min(model.draftLines, PillContent.reviewLines)
        return VStack(alignment: .leading, spacing: 0) {
            DraftEditor(
                text: model.draft, onChange: { model.draft = $0 }, onLines: model.onLines,
                onDone: model.onDraft
            )
            .frame(width: model.textWidth, height: CGFloat(shown) * PillLayout.lineHeight)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                PillKey("insert") {
                    // Over a hidden letter, so that this key is as tall as the ones with letters.
                    KeyCap {
                        Text(" ").overlay { Image(systemName: "return").imageScale(.small) }.frame(width: 12)
                    }
                }
                .accessibilityLabel("Return inserts")
                PillKey("discard") { KeyCap { Text("esc") } }
            }
            .font(Font(PillModel.smallFont))
            .foregroundStyle(Self.dim)
            .frame(width: model.textWidth, height: PillLayout.hintHeight, alignment: .bottomTrailing)
        }
    }

    private func question(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Always write “\(name)”?")
                .lineLimit(1)
                .frame(width: model.textWidth, height: PillLayout.lineHeight, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                PillKey("add") {
                    KeyCap {
                        Text(" ").overlay { Image(systemName: "return").imageScale(.small) }.frame(width: 12)
                    }
                }
                .accessibilityLabel("Return adds it")
                PillKey("no") { KeyCap { Text("esc") } }
            }
            .font(Font(PillModel.smallFont))
            .foregroundStyle(Self.dim)
            .frame(width: model.textWidth, height: PillLayout.hintHeight, alignment: .bottomTrailing)
        }
        .font(Font(PillModel.font))
        .foregroundStyle(Self.white)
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
        .frame(width: model.wordsWidth, alignment: .leading)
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
        .frame(width: model.textWidth, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if let badge = model.content.badge {
                BadgeView(badge: badge).frame(height: PillLayout.lineHeight)
            } else if model.content.showsKeys {
                PillKeys(shortcut: model.shortcut)
                    .font(Font(PillModel.smallFont))
                    .foregroundStyle(Self.dim)
                    .frame(height: PillLayout.lineHeight)
            }
        }
    }
}

/// A key and what it does.
private struct PillKey<Key: View>: View {
    let does: String
    @ViewBuilder let key: Key

    init(_ does: String, @ViewBuilder key: () -> Key) {
        self.does = does
        self.key = key()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            key
            Text(does)
        }
    }
}

/// The keys that work during a dictation.
private struct PillKeys: View {
    let shortcut: Config.Shortcut

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            PillKey("clean") { KeyCap(shortcut.cleanupKey) }
            PillKey("review") { KeyCap(shortcut.reviewKey) }
            PillKey("cancel") { KeyCap { Text("esc") } }
        }
        .font(Font(PillModel.smallFont))
        .fixedSize()
    }
}

/// A small filled label, so that a switch cannot be missed among the words.
private struct BadgeView: View {
    let badge: PillContent.Badge

    var body: some View {
        Text(badge.text)
            .font(Font(PillModel.badgeFont))
            .foregroundStyle(.black)
            .frame(width: PillModel.width(of: badge), height: 18)
            .background(color, in: Capsule())
    }

    private var color: Color {
        switch badge {
        case .cleanupOn, .reviewOn: Color(red: 0.66, green: 0.89, blue: 0.70)
        case .cleanupOff, .reviewOff: Color(red: 1, green: 0.78, blue: 0.4)
        }
    }
}

/// An icon and a few words.
private struct MessageView: View {
    let message: PillContent.Message

    var body: some View {
        HStack(spacing: 10) {
            MessageIcon(message: message)
            MessageWords(text: message.text)
        }
        .font(Font(PillModel.font))
        .frame(height: PillLayout.lineHeight)
    }
}

/// The icon on one side of the notch and a word on the other, each the same distance from its edge.
private struct NotchMessageView: View {
    let message: PillContent.Message
    let notch: CGSize

    var body: some View {
        let side = PillModel.side(message)
        HStack(spacing: notch.width + 2 * PillLayout.notchGap) {
            MessageIcon(message: message).frame(width: side, alignment: .leading)
            MessageWords(text: message.word).frame(width: side, alignment: .trailing)
        }
        .font(Font(PillModel.font))
        .frame(height: notch.height)
    }
}

private struct MessageWords: View {
    let text: String

    var body: some View {
        Text(text).lineLimit(1).foregroundStyle(Color(red: 0.96, green: 0.96, blue: 0.97))
    }
}

private struct MessageIcon: View {
    let message: PillContent.Message

    var body: some View {
        if message == .cleaning {
            ProgressView()
                .controlSize(.small)
                .environment(\.colorScheme, .dark)
                .frame(height: PillLayout.lineHeight)
                .accessibilityHidden(true)
        } else {
            Image(systemName: icon.name).foregroundStyle(icon.color).accessibilityHidden(true)
        }
    }

    private var icon: (name: String, color: Color) {
        switch message {
        case .inserted: ("checkmark", Color(red: 0.44, green: 0.86, blue: 0.55))
        case .copied: ("doc.on.doc", Color(red: 0.54, green: 0.71, blue: 1))
        case .password: ("lock.fill", Color(red: 1, green: 0.54, blue: 0.5))
        case .added: ("checkmark", Color(red: 0.44, green: 0.86, blue: 0.55))
        case .selectWord: ("text.cursor", Color(red: 1, green: 0.54, blue: 0.5))
        case .noModel: ("arrow.down.circle", Color(red: 1, green: 0.78, blue: 0.4))
        // Shown as a spinner instead.
        case .cleaning: ("", .clear)
        case .cleanupFailed: ("exclamationmark.triangle.fill", Color(red: 1, green: 0.78, blue: 0.4))
        }
    }
}

/// At the top, square against the screen's edge and curving out into it. At the bottom, rounded all round.
struct PillShape: Shape {
    let position: Config.Pill.Position

    func path(in rect: CGRect) -> Path {
        let body = rect.insetBy(dx: PillLayout.flare, dy: 0)
        // A pill that is only a line has no room for its full corners.
        let radius = min(PillLayout.radius, rect.height / 2)
        if position != .top {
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
