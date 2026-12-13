import AppKit
import ApplicationServices

/// Where the text cursor of the focused field is, in screen coordinates that start at the bottom left.
/// Nil when the app does not say.
@MainActor
func caretRect() -> CGRect? {
    let system = AXUIElementCreateSystemWide()
    // This runs while a key press waits, so an app that does not answer must not hold it up.
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    guard
        AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
        let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
    else { return nil }
    let element = focused as! AXUIElement

    var selected: CFTypeRef?
    var range = CFRange()
    guard
        AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selected)
            == .success,
        let selected, CFGetTypeID(selected) == AXValueGetTypeID(),
        AXValueGetValue(selected as! AXValue, .cfRange, &range)
    else { return nil }

    func bounds(_ wanted: CFRange) -> CGRect? {
        var wanted = wanted
        var value: CFTypeRef?
        var rect = CGRect.zero
        guard let parameter = AXValueCreate(.cfRange, &wanted),
            AXUIElementCopyParameterizedAttributeValue(
                element, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &value) == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID(),
            AXValueGetValue(value as! AXValue, .cgRect, &rect), rect.height > 0
        else { return nil }
        return rect
    }

    var found = bounds(CFRange(location: range.location, length: 0))
    // Many apps give no size for an empty range: the character before the cursor ends where it is.
    if found == nil, range.location > 0, let before = bounds(CFRange(location: range.location - 1, length: 1))
    {
        found = CGRect(x: before.maxX, y: before.minY, width: 1, height: before.height)
    }
    // Accessibility counts from the top of the first screen, AppKit from its bottom.
    guard let found, let first = NSScreen.screens.first else { return nil }
    return CGRect(x: found.minX, y: first.frame.maxY - found.maxY, width: 1, height: found.height)
}
