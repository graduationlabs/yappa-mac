import AppKit
import SwiftUI
import YappaCore

/// The window the pill lives in. It floats over everything, takes no clicks and never takes the cursor
/// away from the field being dictated into.
@MainActor
final class PillPanel {
    private final class Window: NSPanel {
        /// Only while reviewing does the pill take the keyboard.
        var takesKeys = false
        /// Answers a question in the pill, given the code of a key.
        var onKey: ((Int) -> Bool)?
        override func sendEvent(_ event: NSEvent) {
            if event.type == .keyDown, onKey?(Int(event.keyCode)) == true { return }
            super.sendEvent(event)
        }
        override var canBecomeKey: Bool { takesKeys }
        override var canBecomeMain: Bool { false }
        // Without this macOS moves windows out from under the menu bar.
        override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
    }

    private(set) var window: NSPanel
    /// Waits for what the user does with the words in review.
    private var answer: CheckedContinuation<String?, Never>?
    private var reply: CheckedContinuation<Bool, Never>?
    private let model = PillModel()
    private var position: Config.Pill.Position
    private let caret: @MainActor () -> CGRect?
    private let dock: @MainActor () -> CGRect?
    /// Whether the window is on the desktop now being looked at.
    private let onDesktop: @MainActor (NSWindow) -> Bool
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
        shortcut: Config.Shortcut = Config().shortcut,
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        caret: @escaping @MainActor () -> CGRect? = caretRect,
        dock: @escaping @MainActor () -> CGRect? = dockRect,
        onDesktop: @escaping @MainActor (NSWindow) -> Bool = { $0.isOnActiveSpace }
    ) {
        self.position = position
        self.caret = caret
        self.dock = dock
        self.onDesktop = onDesktop
        model.position = position
        model.palette = palette
        model.shortcut = shortcut
        self.reduceMotion = reduceMotion
        window = Self.makeWindow(model)
    }

    private static func makeWindow(_ model: PillModel) -> NSPanel {
        let window = Window(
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
        let view = NSHostingView(rootView: PillView(model: model))
        view.sizingOptions = []
        window.contentView = view
        // Draws the closed pill once, so that the first opening has something to move from.
        view.layoutSubtreeIfNeeded()
        return window
    }

    var message: PillContent.Message? { model.content.message }

    /// Takes on a new position, color and keys, from the next opening.
    func move(to position: Config.Pill.Position, palette: Config.Pill.Palette, shortcut: Config.Shortcut) {
        model.palette = palette
        model.shortcut = shortcut
        guard position != self.position else { return }
        self.position = position
        if model.content.isOpen { close() }
        model.position = position
        model.fullWidth = position == .floating ? PillLayout.floatingWidth : PillLayout.width
    }

    var isReviewing: Bool { model.content.isReviewing }

    /// Shows the words to be edited and waits. Returns them as they then are, or nil if thrown away.
    func review(_ text: String) async -> String? {
        if !model.content.isOpen { open() }
        // Any closing that was on its way is off.
        moves += 1
        model.draft = text
        model.draftLines = 1
        model.onDraft = { [weak self] in self?.answerReview($0) }
        model.onLines = { [weak self] in self?.fitDraft($0) }
        withAnimation(motion(.easeOut(duration: 0.2))) {
            model.content.review(text)
            model.width = model.fullWidth
            model.height = PillLayout.reviewHeight(lines: model.lines.count)
        }
        let screen = window.screen ?? NSScreen.main ?? NSScreen.screens[0]
        let tall = PillLayout.reviewHeight(lines: PillContent.reviewLines) + model.hangsFrom.height
        window.setFrame(
            PillLayout.taller(window.frame, height: tall, fromTop: model.hangsDown, screen: screen.frame),
            display: true)
        (window as? Window)?.takesKeys = true
        window.ignoresMouseEvents = false
        window.makeKeyAndOrderFront(nil)
        return await withCheckedContinuation { answer = $0 }
    }

    /// Whether the pill has the keyboard, or is about to: the words are in review, or a question is up.
    var isWaiting: Bool { isReviewing || model.content.question != nil }

    /// Brings the keyboard back, after a click elsewhere.
    func focusReview() {
        if isWaiting { window.makeKeyAndOrderFront(nil) }
    }

    /// Asks whether to always write `name`. Return says yes and Esc no.
    func ask(_ name: String) async -> Bool {
        if !model.content.isOpen { open() }
        moves += 1
        withAnimation(motion(.easeOut(duration: 0.2))) {
            model.content.ask(name)
            model.width = model.fullWidth
            model.height = PillLayout.reviewHeight(lines: 1)
        }
        (window as? Window)?.takesKeys = true
        (window as? Window)?.onKey = { [weak self] code in
            switch code {
            // Return, the keypad's Enter and Esc.
            case 36, 76: self?.answerQuestion(true)
            case 53: self?.answerQuestion(false)
            default: return false
            }
            return true
        }
        window.makeKeyAndOrderFront(nil)
        return await withCheckedContinuation { reply = $0 }
    }

    private func answerQuestion(_ yes: Bool) {
        guard let reply else { return }
        self.reply = nil
        dismiss()
        reply.resume(returning: yes)
    }

    /// Gone at once, so that the keyboard is back where it was before anything is pasted.
    private func dismiss() {
        moves += 1
        (window as? Window)?.takesKeys = false
        (window as? Window)?.onKey = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        model.content = PillContent()
        model.progress = 0
    }

    private func fitDraft(_ lines: Int) {
        guard isReviewing else { return }
        model.draftLines = lines
        model.height = PillLayout.reviewHeight(lines: lines)
    }

    private func answerReview(_ text: String?) {
        guard let answer else { return }
        self.answer = nil
        dismiss()
        answer.resume(returning: text)
    }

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
        if position == .floating {
            beside = PillLayout.beside(
                caret: caret(), screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) },
                width: PillLayout.floatingWidth)
            model.position = beside == nil ? .bottom : .floating
            // At the bottom it is the bottom pill in every way.
            model.fullWidth = beside == nil ? PillLayout.width : PillLayout.floatingWidth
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
                    model.position, screen: screen.frame, visible: aboveDock(screen),
                    notch: model.notch.height),
            display: true)
        // macOS can stop putting the window on every desktop, above all over another app in full screen.
        // Setting this again asks it to, and leaves the window and its animation as they were.
        if !wasOpen {
            let behavior = window.collectionBehavior
            window.collectionBehavior = []
            window.collectionBehavior = behavior
        }
        window.orderFrontRegardless()
        makeSureItShows()
        if model.position == .bottom { followDock(on: screen) }
        withAnimation(motion(.linear(duration: PillMotion.duration))) { model.progress = 1 }
        if message == nil { fadeKeys() }
    }

    /// The last resort: a window that is still not on the desktop is replaced, as a restart would.
    private func makeSureItShows() {
        let opening = openings
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard openings == opening, model.content.isOpen, !onDesktop(window) else { return }
            FileHandle.standardError.write(
                Data(
                    "\(Date.now.formatted(.iso8601)) the pill was not on the desktop, so it has a new window\n"
                        .utf8))
            let old = window
            window = Self.makeWindow(model)
            window.setFrame(old.frame, display: true)
            window.alphaValue = old.alphaValue
            old.orderOut(nil)
            window.orderFrontRegardless()
        }
    }

    private func aboveDock(_ screen: NSScreen) -> CGRect {
        PillLayout.above(
            dock: dock(), visible: screen.visibleFrame, screen: screen.frame,
            top: NSScreen.screens.first?.frame.maxY ?? 0)
    }

    /// Moves the bottom pill when a Dock that hides itself slides in or out under it.
    private func followDock(on screen: NSScreen) {
        let opening = openings
        Task {
            while openings == opening, model.content.isOpen {
                try? await Task.sleep(for: .milliseconds(100))
                guard openings == opening, model.content.isOpen, model.position == .bottom else { return }
                let y = PillLayout.window(
                    .bottom, screen: screen.frame, visible: aboveDock(screen), notch: 0
                ).minY
                if window.frame.minY != y { window.setFrameOrigin(NSPoint(x: window.frame.minX, y: y)) }
            }
        }
    }

    /// Takes the keys' names off the line after a moment, to give the words the full width.
    private func fadeKeys() {
        let opening = openings
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard openings == opening else { return }
            withAnimation(motion(.easeOut(duration: 0.2))) { model.content.hideKeys() }
            grow()
        }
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
        guard model.content.isOpen, model.content.message == nil, !isWaiting else { return }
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
        mark(on ? .cleanupOn : .cleanupOff)
    }

    /// The same for review.
    func review(on: Bool) {
        mark(on ? .reviewOn : .reviewOff)
    }

    private func mark(_ badge: PillContent.Badge) {
        model.content.hideKeys()
        model.content.mark(badge)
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
