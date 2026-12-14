import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import YappaCore

/// Watches the keyboard. `handler` returns whether to hide the key from the focused app.
/// Needs the Accessibility permission.
final class KeyTap {
    private let handler: (KeyInput) -> Bool
    private var port: CFMachPort?

    init?(handler: @escaping (KeyInput) -> Bool) {
        self.handler = handler
        let types: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let tap = Unmanaged<KeyTap>.fromOpaque(info!).takeUnretainedValue()
            return tap.receive(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask, callback: callback,
                userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return nil }
        self.port = port
        CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, port, 0), .commonModes)
    }

    deinit {
        if let port { CFMachPortInvalidate(port) }
    }

    // The bits that tell the left and right modifier keys apart.
    private static let sides: [Int: UInt64] = [
        59: 0x1, 56: 0x2, 60: 0x4, 55: 0x8, 54: 0x10, 58: 0x20, 61: 0x40, 62: 0x2000, 63: 0x800000,
    ]

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return false
        }
        // The paste Yappa presses itself passes straight through.
        if event.getIntegerValueField(.eventSourceUserData) == Inserter.marker { return false }
        let code = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        var modifiers: Set<Modifier> = []
        if flags.contains(.maskControl) { modifiers.insert(.control) }
        if flags.contains(.maskAlternate) { modifiers.insert(.option) }
        if flags.contains(.maskShift) { modifiers.insert(.shift) }
        if flags.contains(.maskCommand) { modifiers.insert(.command) }
        let kind: KeyInput.Kind =
            switch type {
            case .keyDown: .down
            case .keyUp: .up
            default: .modifiersChanged
            }
        return handler(
            KeyInput(
                kind, code: code, pressed: Self.sides[code].map { flags.rawValue & $0 != 0 } ?? false,
                modifiers: modifiers,
                isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
                // The same clock as `systemUptime`.
                time: TimeInterval(event.timestamp) / 1_000_000_000))
    }
}

/// The shortcuts macOS itself currently has switched on.
func systemShortcuts() -> [KeyCombo] {
    var list: Unmanaged<CFArray>?
    guard CopySymbolicHotKeys(&list) == noErr,
        let entries = list?.takeRetainedValue() as? [[String: Any]]
    else { return [] }
    return entries.compactMap { entry in
        guard entry[kHISymbolicHotKeyEnabled] as? Bool == true,
            let code = entry[kHISymbolicHotKeyCode] as? Int,
            let flags = entry[kHISymbolicHotKeyModifiers] as? Int
        else { return nil }
        let bits: [(Int, Modifier)] = [
            (controlKey, .control), (optionKey, .option), (shiftKey, .shift), (cmdKey, .command),
        ]
        return KeyCombo(modifiers: Set(bits.filter { flags & $0.0 != 0 }.map(\.1)), code: code)
    }
}
