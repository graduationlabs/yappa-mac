import CoreGraphics

/// The pill's size and place, in points. Screen coordinates start at the bottom left.
public enum PillLayout {
    /// The screen to open on: the one with most of `window` (using `pointer` when `window` spans
    /// multiple screens, such as Finder's desktop), else the one holding `pointer`, or nil.
    public static func screen(with window: CGRect?, pointer: CGPoint?, among screens: [CGRect]) -> Int? {
        if let window {
            let areas = screens.map { screen -> CGFloat in
                let shared = screen.intersection(window)
                return shared.isNull ? 0 : shared.width * shared.height
            }
            let spanned = zip(screens, areas).filter { screen, area in
                area >= screen.width * screen.height * 0.5
            }.count
            if spanned > 1, let pointer, let pointed = screens.firstIndex(where: { $0.contains(pointer) }),
                areas[pointed] > 0
            {
                return pointed
            }
            if let most = areas.max(), most > 0 { return areas.firstIndex(of: most) }
        }
        if let pointer {
            return screens.firstIndex { $0.contains(pointer) }
        }
        return nil
    }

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
    public static let floatingWidth: CGFloat = 340
    /// Between the text cursor and a floating pill.
    public static let cursorGap: CGFloat = 8

    /// Where a pill beside the cursor goes.
    public struct Beside: Equatable, Sendable {
        public var window: CGRect
        /// Under the cursor, growing downwards. Otherwise above it, growing upwards.
        public var below: Bool
    }

    /// Beside the text cursor. Nil when the app does not say where that is, or says somewhere off every
    /// screen. `screens` holds each display's whole frame and its usable part.
    public static func beside(
        caret: CGRect?, screens: [(frame: CGRect, visible: CGRect)], width: CGFloat
    ) -> Beside? {
        guard let anchor = caret,
            let screen = screens.first(where: { $0.frame.contains(CGPoint(x: anchor.minX, y: anchor.midY)) })
        else { return nil }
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

    public static func height(lines: Int) -> CGFloat {
        CGFloat(min(max(lines, 1), PillContent.maxLines)) * lineHeight + padding.top + padding.bottom
    }

    /// The line under the words in review that says what the keys do.
    public static let hintHeight: CGFloat = 22

    /// The height of a pill in review, with room for up to ten lines.
    public static func reviewHeight(lines: Int) -> CGFloat {
        CGFloat(min(max(lines, 1), PillContent.reviewLines)) * lineHeight + hintHeight + padding.top
            + padding.bottom
    }

    /// The window made tall enough for review, keeping the edge the pill grows from and staying on the screen.
    public static func taller(_ window: CGRect, height: CGFloat, fromTop: Bool, screen: CGRect) -> CGRect {
        var result = window
        result.size.height = height
        result.origin.y = fromTop ? window.maxY - height : window.minY
        result.origin.y = min(max(result.origin.y, screen.minY), screen.maxY - height)
        return result
    }

    /// The size of a pill that only holds a message. `notch` is the notch the pill hangs from, or zero,
    /// and `side` the width of the wider of the icon and the word. Beside a notch there is nothing below
    /// it, so the height, which is measured below the notch, is 0.
    public static func size(of message: PillContent.Message, notch: CGSize, side: CGFloat) -> CGSize {
        guard notch.width > 0 else { return CGSize(width: message.width, height: height(lines: 1)) }
        // Both sides are the same, so the notch stays in the middle.
        return CGSize(width: notch.width + 2 * (notchGap + side + notchEnd), height: 0)
    }

    /// `visible`, reaching down to the Dock if it shows on this screen and to the bottom edge if not. What
    /// macOS says is visible is not used for that: it leaves no room for a Dock that hides itself, and can keep
    /// room on a screen the Dock has left. `dock` is the Dock as the Accessibility interface reports it, with y
    /// counted down from the top of the first display, of height `top`; without it, `visible` is all there is.
    public static func above(dock: CGRect?, visible: CGRect, screen: CGRect, top: CGFloat) -> CGRect {
        guard let dock else { return visible }
        // A Dock along the bottom of this screen with more than half of it in view. A hidden one is below.
        let shown = top - screen.minY - dock.midY
        let here =
            dock.width > dock.height && dock.midX >= screen.minX && dock.midX < screen.maxX
            && shown > 0 && shown < 2 * dock.height
        let floor = here ? top - dock.minY : screen.minY
        return CGRect(x: visible.minX, y: floor, width: visible.width, height: visible.maxY - floor)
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
            case .bottom, .floating: visible.minY + margin
            }
        return CGRect(origin: CGPoint(x: (screen.midX - size.width / 2).rounded(), y: y), size: size)
    }
}
