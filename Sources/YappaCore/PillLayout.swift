import CoreGraphics

/// The pill's size and place, in points. Screen coordinates start at the bottom left.
public enum PillLayout {
    public static let width: CGFloat = 520
    /// How far the top pill curves out where it meets the edge of the screen, like the notch.
    public static let flare: CGFloat = 8
    public static let radius: CGFloat = 12
    /// Room on each side for the opening motion, which goes a little wider than the pill before settling.
    public static let slack: CGFloat = 12
    public static let lineHeight: CGFloat = 21
    /// Room above and below the words.
    public static let padding = (top: CGFloat(11), side: CGFloat(16), bottom: CGFloat(12))
    /// The gap under the bottom pill.
    public static let margin: CGFloat = 12

    /// Beside the notch: the room between it and what a message shows, and between that and the edge.
    public static let notchGap: CGFloat = 10
    public static let notchEnd: CGFloat = padding.side

    public static var textWidth: CGFloat { width - 2 * padding.side }

    /// Narrower than elsewhere, to cover less of what is being written.
    public static let cursorWidth: CGFloat = 340
    /// Between the cursor and the pill beside it.
    public static let cursorGap: CGFloat = 8

    /// Where a pill beside the cursor goes.
    public struct Beside: Equatable, Sendable {
        public var window: CGRect
        /// Under the cursor, growing downwards. Otherwise above it, growing upwards.
        public var below: Bool
    }

    /// Beside the text cursor, or beside the mouse pointer where the app does not say where that is. Nil
    /// when neither is on a screen. `screens` holds each display's whole frame and its usable part.
    public static func beside(
        caret: CGRect?, mouse: CGPoint?, screens: [(frame: CGRect, visible: CGRect)], width: CGFloat
    ) -> Beside? {
        let pointer = mouse.map { CGRect(origin: $0, size: CGSize(width: 1, height: 1)) }
        for anchor in [caret, pointer].compactMap({ $0 }) {
            let point = CGPoint(x: anchor.minX, y: anchor.midY)
            guard let screen = screens.first(where: { $0.frame.contains(point) }) else { continue }
            let size = CGSize(width: width + 2 * (flare + slack), height: height(lines: PillContent.maxLines))
            let visible = screen.visible
            // Below, unless the longest dictation would not fit there.
            let below = anchor.minY - cursorGap - size.height >= visible.minY
            let y = below ? anchor.minY - cursorGap - size.height : anchor.maxY + cursorGap
            // The pill starts a little left of the cursor and never leaves the screen.
            let left = min(max(anchor.minX - padding.side, visible.minX), visible.maxX - width)
            return Beside(
                window: CGRect(
                    origin: CGPoint(x: (left - flare - slack).rounded(), y: y.rounded()), size: size),
                below: below)
        }
        return nil
    }

    public static func height(lines: Int) -> CGFloat {
        CGFloat(min(max(lines, 1), PillContent.maxLines)) * lineHeight + padding.top + padding.bottom
    }

    /// The size of a pill that only holds a message. `notch` is the notch the pill hangs from, or zero,
    /// and `side` the width of the wider of the icon and the word. Beside a notch there is nothing below
    /// it, so the height, which is measured below the notch, is 0.
    public static func size(of message: PillContent.Message, notch: CGSize, side: CGFloat) -> CGSize {
        guard notch.width > 0 else { return CGSize(width: message.width, height: height(lines: 1)) }
        // Both sides are the same, so the notch stays in the middle.
        return CGSize(width: notch.width + 2 * (notchGap + side + notchEnd), height: 0)
    }

    /// The window that holds the pill, big enough for its largest size. `screen` is the whole display,
    /// `visible` the part without the menu bar and Dock, and `notch` the height of the notch, or 0.
    public static func window(
        _ position: Config.Pill.Position, screen: CGRect, visible: CGRect, notch: CGFloat
    ) -> CGRect {
        let size = CGSize(
            width: width + 2 * (flare + slack),
            height: height(lines: PillContent.maxLines) + (position == .top ? notch : 0))
        let y =
            switch position {
            case .top: screen.maxY - size.height
            case .bottom, .cursor: visible.minY + margin
            }
        return CGRect(origin: CGPoint(x: (screen.midX - size.width / 2).rounded(), y: y), size: size)
    }
}
