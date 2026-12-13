import AppKit
import ApplicationServices
import Carbon.HIToolbox
import YappaCore

/// The words on the clipboard, handed over only when something asks for them. That is how Yappa knows
/// whether anything took them.
final class Offer: NSObject, NSPasteboardItemDataProvider, @unchecked Sendable {
    enum Read: Equatable {
        case no
        /// Asked for before Command-V, such as by a clipboard manager. A later read cannot then be seen.
        case early
        case afterPaste
    }

    private let text: String
    private let lock = NSLock()
    private var pasting = false
    private var state = Read.no

    init(_ text: String) {
        self.text = text
    }

    var read: Read { lock.withLock { state } }

    /// Call just before pressing Command-V.
    func pasteStarts() {
        lock.withLock { pasting = true }
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?, item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        lock.withLock { state = pasting ? .afterPaste : .early }
        item.setString(text, forType: type)
    }
}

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
    /// How long to wait for something to ask for the words.
    var patience = Duration.seconds(1)
    /// How long the app then has to finish, before the clipboard is put back.
    var settle = Duration.milliseconds(500)

    /// Calls `report` as soon as it is known whether the words were taken. If they were, the clipboard is
    /// then put back as it was; if not, they stay on it.
    func insert(_ text: String, report: (Bool) -> Void) async {
        let target = target()
        guard target.takesPaste else {
            keep(text)
            return report(false)
        }
        let previous = contents()
        let offer = Offer(text)
        let item = NSPasteboardItem()
        item.setDataProvider(offer, forTypes: [.string])
        item.setData(Data(), forType: Self.transient)
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        let ours = pasteboard.changeCount

        offer.pasteStarts()
        await paste()
        let deadline = ContinuousClock.now + patience
        while offer.read == .no, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        // After an early read nothing more can be seen, so only a certain field counts.
        let taken = offer.read == .afterPaste || (offer.read == .early && target == .textField)
        report(taken)
        if taken { try? await Task.sleep(for: settle) }
        // Something copied in the meantime is newer, and stays.
        guard pasteboard.changeCount == ours else { return }
        if taken {
            pasteboard.clearContents()
            if !previous.isEmpty { pasteboard.writeObjects(previous) }
        } else {
            keep(text)
        }
    }

    private func keep(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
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
        secureInput: IsSecureEventInputEnabled(),
        app: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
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
