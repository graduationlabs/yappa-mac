import AppKit
import SwiftUI
import YapperCore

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

    init(position: Config.Pill.Position) {
        self.position = position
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
        let view = NSHostingView(rootView: PillView(model: model, position: position))
        view.sizingOptions = []
        window.contentView = view
    }

    /// Opens on the screen that has the keyboard.
    func open() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        model.notch = screen.safeAreaInsets.top
        model.content.open()
        window.setFrame(
            PillLayout.window(
                position, screen: screen.frame, visible: screen.visibleFrame, notch: model.notch),
            display: true)
        window.orderFrontRegardless()
    }

    func hear(_ words: String) {
        model.content.hear(words)
    }

    func close() {
        model.content.close()
        window.orderOut(nil)
    }
}
