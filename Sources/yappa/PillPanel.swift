import AppKit
import SwiftUI
import YappaCore

/// The window the pill lives in. It floats over everything, takes no clicks and never takes the cursor
/// away from the field being dictated into.
@MainActor
final class PillPanel {
    private final class Window: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
        // Without this macOS moves windows out from under the menu bar.
        override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
    }

    let window: NSPanel
    private let model = PillModel()
    private let position: Config.Pill.Position
    private let caret: @MainActor () -> CGRect?
    /// Counts openings and closings, so that an old closing never hides a newer pill.
    private var moves = 0
    /// Count dictations shown and cleanup switches, so that an old note never changes a newer one.
    private var openings = 0
    private var switches = 0
    private let reduceMotion: () -> Bool
    /// Whether the pill on the window now is the one nobody is meant to see.
    private var rehearsing = false

    /// `reduceMotion` is asked each time, so that a change in System Settings applies at once.
    init(
        position: Config.Pill.Position, palette: Config.Pill.Palette = Config().pill.color,
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        cursorWidth: Config.Pill.CursorWidth = .narrow, caret: @escaping @MainActor () -> CGRect? = caretRect
    ) {
        self.position = position
        self.caret = caret
        model.position = position
        if position == .cursor && cursorWidth == .narrow { model.fullWidth = PillLayout.narrowWidth }
        self.reduceMotion = reduceMotion
        window = Window(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
            defer: false)
        window.level = .statusBar
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        let view = NSHostingView(rootView: PillView(model: model, palette: palette))
        view.sizingOptions = []
        window.contentView = view
        // Draws the closed pill once, so that the first opening has something to move from.
        view.layoutSubtreeIfNeeded()
    }

    var message: PillContent.Message? { model.content.message }

    /// Opens, says something and closes without being seen. macOS prepares the window, the glow and the text
    /// the first time they are drawn, which made the first opening move differently from all the later ones.
    func rehearse() async {
        guard !model.content.isOpen else { return }
        show(nil)
        rehearsing = true
        // Not zero, so that it is still drawn, but far below anything a screen can show.
        window.alphaValue = 0.001
        let step = Duration.seconds(PillMotion.duration + 0.1)
        try? await Task.sleep(for: step)
        guard rehearsing else { return }
        withAnimation(motion(.easeOut(duration: 0.2))) {
            model.content.say(.inserted)
            fit(.inserted)
        }
        try? await Task.sleep(for: step)
        guard rehearsing else { return }
        close()
        try? await Task.sleep(for: step)
        if rehearsing { endRehearsal() }
    }

    /// Puts the pill back as if it had never opened.
    private func endRehearsal() {
        rehearsing = false
        moves += 1
        model.content = PillContent()
        model.progress = 0
        window.orderOut(nil)
        window.alphaValue = 1
    }

    /// Opens on the screen that has the keyboard.
    func open() {
        show(nil)
    }

    private func show(_ message: PillContent.Message?) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        // A real pill takes over from the unseen one, and opens from closed like any other.
        if rehearsing { endRehearsal() }
        moves += 1
        openings += 1
        let wasOpen = model.content.isOpen
        model.notch = notch(of: screen)
        model.still = reduceMotion()
        // Asked at each opening, and then the pill stays where it is.
        var beside: PillLayout.Beside?
        if position == .cursor {
            beside = PillLayout.beside(
                caret: caret(), mouse: NSEvent.mouseLocation,
                screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) }, width: model.fullWidth)
            model.position = beside == nil ? .bottom : .cursor
            model.below = beside?.below ?? false
        }
        model.level = Glow.still
        // A pill that is already there glides to its new shape. A new one has it before it shows.
        withAnimation(wasOpen ? motion(.easeOut(duration: 0.2)) : nil) {
            model.content.open()
            if let message { model.content.say(message) }
            fit(message)
        }
        window.setFrame(
            beside?.window
                ?? PillLayout.window(
                    model.position, screen: screen.frame, visible: screen.visibleFrame,
                    notch: model.notch.height),
            display: true)
        window.orderFrontRegardless()
        withAnimation(motion(.linear(duration: PillMotion.duration))) { model.progress = 1 }
    }

    /// Sizes the pill for a message, or for the first line of a dictation.
    private func fit(_ message: PillContent.Message?) {
        let size =
            message.map {
                PillLayout.size(of: $0, notch: model.hangsFrom, side: PillModel.side($0))
            }
            ?? CGSize(width: model.fullWidth, height: PillLayout.height(lines: 1))
        model.width = min(size.width, max(model.fullWidth, model.hangsFrom.width > 0 ? size.width : 0))
        model.height = size.height
    }

    func hear(_ words: String) {
        model.content.hear(words)
        guard model.content.message == nil else { return }
        grow()
    }

    private func grow() {
        guard model.content.isOpen, model.content.message == nil else { return }
        let height = PillLayout.height(lines: model.lines.count)
        if height != model.height {
            withAnimation(motion(.easeOut(duration: 0.15))) { model.height = height }
        }
    }

    var content: PillContent { model.content }

    /// Shrinks to a spinner and "Cleaning up", which stays until the next message says how it went.
    func clean(_ words: String) {
        guard model.content.isOpen, model.content.message == nil else { return }
        model.level = Glow.still
        withAnimation(motion(.easeOut(duration: 0.2))) {
            model.content.clean(words)
            fit(.cleaning)
        }
    }

    /// Says for a moment that cleanup was turned on or off.
    func cleanup(_ on: Bool) {
        model.content.mark(on ? .cleanupOn : .cleanupOff)
        grow()
        switches += 1
        let this = switches
        let opening = openings
        Task {
            try? await Task.sleep(for: .milliseconds(1_500))
            guard switches == this, openings == opening else { return }
            model.content.mark(nil)
            grow()
        }
    }

    /// Shows a message, leaves it long enough to read and closes. Opens the pill if it is closed.
    func say(_ message: PillContent.Message) {
        if model.content.isOpen {
            withAnimation(motion(.easeOut(duration: 0.2))) {
                model.content.say(message)
                fit(message)
            }
        } else {
            show(message)
        }
        moves += 1
        let saying = moves
        Task {
            try? await Task.sleep(for: message == .password ? .seconds(2) : .milliseconds(1_200))
            if moves == saying { close() }
        }
    }

    /// Lets the glow follow how loud the voice is.
    func hear(level: Double) {
        guard model.content.isOpen, !model.still else { return }
        model.level = Glow.follow(model.level, toward: level)
    }

    /// Closes the way it opened, then takes the window away.
    func close() {
        moves += 1
        let closing = moves
        model.content.close()
        if reduceMotion() {
            model.progress = 0
            window.orderOut(nil)
            return
        }
        withAnimation(.linear(duration: PillMotion.duration), completionCriteria: .removed) {
            model.progress = 0
        } completion: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, self.moves == closing else { return }
                self.window.orderOut(nil)
            }
        }
    }

    /// Nothing moves for someone who has asked macOS to reduce motion.
    private func motion(_ animation: Animation) -> Animation? {
        reduceMotion() ? nil : animation
    }

    private func notch(of screen: NSScreen) -> CGSize {
        let height = screen.safeAreaInsets.top
        guard height > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea
        else { return .zero }
        return CGSize(width: screen.frame.width - left.width - right.width, height: height)
    }
}
