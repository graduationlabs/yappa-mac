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

/// The frame of the window that has the keyboard, in screen coordinates that start at the bottom left.
/// Nil when the app does not say.
@MainActor
func activeWindowRect() -> CGRect? {
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.2)
    func element(_ from: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(from, attribute as CFString, &value) == .success, let value,
            CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }
    guard
        let app = element(system, kAXFocusedApplicationAttribute)
            ?? NSWorkspace.shared.frontmostApplication.map({
                AXUIElementCreateApplication($0.processIdentifier)
            })
    else { return nil }
    AXUIElementSetMessagingTimeout(app, 0.2)
    guard
        let window = element(app, kAXFocusedWindowAttribute) ?? element(app, kAXMainWindowAttribute)
    else { return nil }
    var position: CFTypeRef?
    var size: CFTypeRef?
    var rect = CGRect.zero
    guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
        AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
        let position, CFGetTypeID(position) == AXValueGetTypeID(),
        let size, CFGetTypeID(size) == AXValueGetTypeID(),
        AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
        AXValueGetValue(size as! AXValue, .cgSize, &rect.size),
        let first = NSScreen.screens.first
    else { return nil }
    rect.origin.y = first.frame.maxY - rect.maxY
    return rect
}

/// Notes which app and field have the keyboard, and returns a way back to them.
@MainActor
func rememberFocus() -> @MainActor () async -> Void {
    let app = NSWorkspace.shared.frontmostApplication?.processIdentifier
    let system = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(system, 0.2)
    var focused: CFTypeRef?
    AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused)
    let element = focused
    return {
        // Through Accessibility, which works from the background where `activate` may be refused.
        if let app, NSWorkspace.shared.frontmostApplication?.processIdentifier != app {
            let target = AXUIElementCreateApplication(app)
            AXUIElementSetMessagingTimeout(target, 0.5)
            AXUIElementSetAttributeValue(target, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
        if let element, CFGetTypeID(element) == AXUIElementGetTypeID() {
            AXUIElementSetAttributeValue(
                element as! AXUIElement, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
        try? await Task.sleep(for: .milliseconds(150))
    }
}
