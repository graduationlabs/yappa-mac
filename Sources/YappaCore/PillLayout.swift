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

    public static var textWidth: CGFloat { width - 2 * padding.side }

    public static func height(lines: Int) -> CGFloat {
        CGFloat(min(max(lines, 1), PillContent.maxLines)) * lineHeight + padding.top + padding.bottom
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
            case .bottom: visible.minY + margin
            }
        return CGRect(origin: CGPoint(x: (screen.midX - size.width / 2).rounded(), y: y), size: size)
    }
}
