import AppKit
import ApplicationServices
import Carbon.HIToolbox

/// What is selected in the app with the keyboard. Needs the Accessibility permission.
@MainActor
struct SelectionReader {
    var pasteboard = NSPasteboard.general
    var selected: @MainActor () -> String? = accessibilitySelection
    var copy: @MainActor () async -> Void = { await pressCommand(kVK_ANSI_C) }
    /// How long an app has to copy.
    var patience = Duration.milliseconds(500)

    /// Asks the app what is selected. Many, such as editors built on web pages, do not say, so the selection is
    /// then copied and the clipboard put back.
    func read() async -> String? {
        if let text = selected(), !text.isEmpty { return text }
        let previous = pasteboard.copiedItems()
        let before = pasteboard.changeCount
        await copy()
        let deadline = ContinuousClock.now + patience
        while pasteboard.changeCount == before, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        // Nothing was copied, so the clipboard is as it was.
        guard pasteboard.changeCount != before else { return nil }
        let text = pasteboard.string(forType: .string)
        pasteboard.clearContents()
        if !previous.isEmpty { pasteboard.writeObjects(previous) }
        return text
    }
}

extension NSPasteboard {
    /// A copy of everything on the clipboard, which may be more than text.
    func copiedItems() -> [NSPasteboardItem] {
        (pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}

@MainActor
func accessibilitySelection() -> String? {
    let system = AXUIElementCreateSystemWide()
    // This runs after a key press, so an app that does not answer must not hold it up.
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    guard
        AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
        let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
    else { return nil }
    var selected: CFTypeRef?
    guard
        AXUIElementCopyAttributeValue(
            focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &selected) == .success
    else { return nil }
    return selected as? String
}
