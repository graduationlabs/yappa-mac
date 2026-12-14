import AppKit
import ApplicationServices

/// Where the Dock is, or would be if it is hidden. Nil without the Accessibility permission.
func dockRect() -> CGRect? {
    guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
    else { return nil }
    let app = AXUIElementCreateApplication(dock.processIdentifier)
    // The dictation must not wait for a Dock that does not answer.
    AXUIElementSetMessagingTimeout(app, 0.1)
    var children: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &children) == .success,
        let list = (children as? [AXUIElement])?.first
    else { return nil }
    var position: CFTypeRef?
    var size: CFTypeRef?
    var rect = CGRect.zero
    guard AXUIElementCopyAttributeValue(list, kAXPositionAttribute as CFString, &position) == .success,
        AXUIElementCopyAttributeValue(list, kAXSizeAttribute as CFString, &size) == .success,
        let position, AXValueGetValue(position as! AXValue, .cgPoint, &rect.origin),
        let size, AXValueGetValue(size as! AXValue, .cgSize, &rect.size)
    else { return nil }
    return rect
}
