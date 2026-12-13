import AppKit
import ApplicationServices
import Carbon.HIToolbox
import YappaCore

/// Puts the words where the cursor is, by way of the clipboard. Needs the Accessibility permission.
@MainActor
struct Inserter {
    /// Marks the keys Yappa presses itself, so that it does not react to them.
    nonisolated static let marker: Int64 = 0x7961_7070
    /// Asks clipboard managers not to keep the words.
    static let transient = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    var pasteboard = NSPasteboard.general
    var target: @MainActor () -> InsertionTarget = focusedTarget
    var paste: @MainActor () async -> Void = pressPaste
    /// How long the app gets to read the clipboard before it is put back.
    var settle = Duration.milliseconds(500)

    /// Returns whether the words are known to be in a field. If not, they are on the clipboard.
    func insert(_ text: String) async -> Bool {
        let delivery = target().delivery
        let previous = delivery == .pasteAndRestore ? contents() : []
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        if delivery == .pasteAndRestore { pasteboard.setData(Data(), forType: Self.transient) }
        let ours = pasteboard.changeCount
        guard delivery != .copy else { return false }

        await paste()
        guard delivery == .pasteAndRestore else { return false }
        try? await Task.sleep(for: settle)
        // Something copied in the meantime is newer, and stays.
        guard pasteboard.changeCount == ours else { return true }
        pasteboard.clearContents()
        if !previous.isEmpty { pasteboard.writeObjects(previous) }
        return true
    }

    /// A copy of everything on the clipboard, which may be more than text.
    private func contents() -> [NSPasteboardItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types {
                if let data = item.data(forType: type) { copy.setData(data, forType: type) }
            }
            return copy
        }
    }
}

/// Asks macOS what has the keyboard.
@MainActor
func focusedTarget() -> InsertionTarget {
    let system = AXUIElementCreateSystemWide()
    // This runs while a key press waits, so an app that does not answer must not hold it up.
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    var element: AXUIElement?
    if AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
        let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
    {
        element = (focused as! AXUIElement)
    }
    func text(_ attribute: String) -> String? {
        var value: CFTypeRef?
        guard let element,
            AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success
        else { return nil }
        return value as? String
    }
    func settable(_ attribute: String) -> Bool {
        var result = DarwinBoolean(false)
        guard let element,
            AXUIElementIsAttributeSettable(element, attribute as CFString, &result) == .success
        else { return false }
        return result.boolValue
    }
    return InsertionTarget(
        role: text(kAXRoleAttribute), subrole: text(kAXSubroleAttribute),
        editable: settable(kAXValueAttribute) || settable(kAXSelectedTextAttribute),
        secureInput: IsSecureEventInputEnabled())
}

/// Presses Command-V.
@MainActor
func pressPaste() async {
    // A shortcut key that is still held down would turn this into another combination.
    let held: CGEventFlags = [.maskAlternate, .maskControl, .maskShift]
    for _ in 0..<50 where !CGEventSource.flagsState(.hidSystemState).isDisjoint(with: held) {
        try? await Task.sleep(for: .milliseconds(20))
    }
    let source = CGEventSource(stateID: .privateState)
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: down)
        event?.flags = .maskCommand
        event?.setIntegerValueField(.eventSourceUserData, value: Inserter.marker)
        event?.post(tap: .cgSessionEventTap)
    }
}
