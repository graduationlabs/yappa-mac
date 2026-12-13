import AppKit
import SwiftUI
import YappaCore

/// The words in review, as a text field. Return inserts, Shift-Return starts a new line, Esc discards.
struct DraftEditor: NSViewRepresentable {
    let text: String
    let onChange: @MainActor (String) -> Void
    let onLines: @MainActor (Int) -> Void
    let onDone: @MainActor (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = TextView()
        view.delegate = context.coordinator
        view.string = text
        view.isRichText = false
        view.allowsUndo = true
        view.drawsBackground = false
        view.font = PillModel.font
        view.textColor = NSColor(white: 0.96, alpha: 1)
        view.insertionPointColor = .white
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.isVerticallyResizable = true
        view.autoresizingMask = .width
        view.textContainer?.widthTracksTextView = true
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = PillLayout.lineHeight
        paragraph.maximumLineHeight = PillLayout.lineHeight
        view.defaultParagraphStyle = paragraph
        view.typingAttributes[.paragraphStyle] = paragraph
        view.textStorage?.addAttribute(
            .paragraphStyle, value: paragraph,
            range: NSRange(location: 0, length: (view.string as NSString).length))
        view.setSelectedRange(NSRange(location: (view.string as NSString).length, length: 0))
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.editor = self
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var editor: DraftEditor
        init(_ editor: DraftEditor) { self.editor = editor }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            editor.onChange(view.string)
            report(view)
        }

        func report(_ view: NSTextView) {
            guard let layout = view.layoutManager, let container = view.textContainer else { return }
            layout.ensureLayout(for: container)
            let height = layout.usedRect(for: container).height
            editor.onLines(max(1, Int((height / PillLayout.lineHeight).rounded(.up))))
        }

        func textView(_ view: NSTextView, doCommandBy selector: Selector) -> Bool {
            switch selector {
            case #selector(NSResponder.insertNewline(_:)):
                if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                    view.insertNewlineIgnoringFieldEditor(nil)
                } else {
                    editor.onDone(view.string)
                }
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                editor.onDone(nil)
                return true
            default:
                return false
            }
        }
    }

    final class TextView: NSTextView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Once the view has its size, so that the lines can be counted.
            Task { @MainActor in
                window?.makeFirstResponder(self)
                (delegate as? Coordinator)?.report(self)
                scrollRangeToVisible(selectedRange())
            }
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        /// Yappa has no Edit menu, so the usual editing keys have to be answered here.
        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard flags.subtracting(.shift) == .command else {
                return super.performKeyEquivalent(with: event)
            }
            switch (event.charactersIgnoringModifiers?.lowercased(), flags.contains(.shift)) {
            case ("x", false): cut(nil)
            case ("c", false): copy(nil)
            case ("v", false): pasteAsPlainText(nil)
            case ("a", false): selectAll(nil)
            case ("z", false): undoManager?.undo()
            case ("z", true): undoManager?.redo()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
    }
}
