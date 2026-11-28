import Foundation
import AppKit
import CoreGraphics

enum MouseButton: String {
    case left = "l", right = "r", middle = "m"

    var cgButton: CGMouseButton {
        switch self {
        case .left: return .left
        case .right: return .right
        case .middle: return .center
        }
    }

    var downType: CGEventType {
        switch self {
        case .left: return .leftMouseDown
        case .right: return .rightMouseDown
        case .middle: return .otherMouseDown
        }
    }

    var upType: CGEventType {
        switch self {
        case .left: return .leftMouseUp
        case .right: return .rightMouseUp
        case .middle: return .otherMouseUp
        }
    }

    var dragType: CGEventType {
        switch self {
        case .left: return .leftMouseDragged
        case .right: return .rightMouseDragged
        case .middle: return .otherMouseDragged
        }
    }
}

/// Synthesises mouse and keyboard events with CGEvent.
/// Requires the Accessibility permission (System Settings > Privacy & Security > Accessibility).
final class InputController {
    static let shared = InputController()

    private let source = CGEventSource(stateID: .hidSystemState)
    private var pressed: Set<MouseButton> = []

    // Double-click detection
    private var lastClickTime: TimeInterval = 0
    private var lastClickButton: MouseButton?
    private var lastClickLocation: CGPoint = .zero
    private var clickCount: Int64 = 1

    // Sub-pixel remainders
    private var scrollRemX = 0.0
    private var scrollRemY = 0.0

    // MARK: Mouse

    private var cursorLocation: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    func moveMouse(dx: Double, dy: Double) {
        let current = cursorLocation
        let target = clampToDisplays(CGPoint(x: current.x + dx, y: current.y + dy), from: current)

        let type: CGEventType
        let button: CGMouseButton
        if pressed.contains(.left) { type = .leftMouseDragged; button = .left }
        else if pressed.contains(.right) { type = .rightMouseDragged; button = .right }
        else if pressed.contains(.middle) { type = .otherMouseDragged; button = .center }
        else { type = .mouseMoved; button = .left }

        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button) else { return }
        e.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx.rounded()))
        e.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy.rounded()))
        e.post(tap: .cghidEventTap)
    }

    /// - Parameter clickCount: forces the click count (e.g. 1 for tap-and-drag) instead of auto-detecting.
    func mouseButton(_ button: MouseButton, action: String, modifiers: Set<String> = [], clickCount forced: Int64? = nil) {
        switch action {
        case "down":
            buttonDown(button, modifiers: modifiers, forcedCount: forced)
        case "up":
            buttonUp(button, modifiers: modifiers)
        case "dbl":
            buttonDown(button, modifiers: modifiers); buttonUp(button, modifiers: modifiers)
            buttonDown(button, modifiers: modifiers); buttonUp(button, modifiers: modifiers)
        default: // click
            buttonDown(button, modifiers: modifiers)
            buttonUp(button, modifiers: modifiers)
        }
    }

    private func buttonDown(_ button: MouseButton, modifiers: Set<String>, forcedCount: Int64? = nil) {
        let loc = cursorLocation
        let now = ProcessInfo.processInfo.systemUptime
        if lastClickButton == button,
           now - lastClickTime < NSEvent.doubleClickInterval,
           hypot(loc.x - lastClickLocation.x, loc.y - lastClickLocation.y) < 6 {
            clickCount += 1
        } else {
            clickCount = 1
        }
        if let forcedCount { clickCount = forcedCount }
        lastClickTime = now
        lastClickButton = button
        lastClickLocation = loc

        pressed.insert(button)
        postButton(button.downType, button: button, at: loc, modifiers: modifiers)
    }

    private func buttonUp(_ button: MouseButton, modifiers: Set<String>) {
        pressed.remove(button)
        postButton(button.upType, button: button, at: cursorLocation, modifiers: modifiers)
    }

    private func postButton(_ type: CGEventType, button: MouseButton, at loc: CGPoint, modifiers: Set<String>) {
        guard let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: loc, mouseButton: button.cgButton) else { return }
        e.setIntegerValueField(.mouseEventClickState, value: clickCount)
        if button == .middle { e.setIntegerValueField(.mouseEventButtonNumber, value: 2) }
        let flags = KeyMap.flags(for: modifiers)
        if !flags.isEmpty { e.flags = flags }
        e.post(tap: .cghidEventTap)
    }

    func releaseAllButtons() {
        for b in pressed { buttonUp(b, modifiers: []) }
        pressed.removeAll()
    }

    /// Scroll by pixels. Positive y scrolls content down (towards the top of the document).
    func scroll(dx: Double, dy: Double) {
        scrollRemX += dx
        scrollRemY += dy
        let ix = Int32(scrollRemX.rounded(.towardZero))
        let iy = Int32(scrollRemY.rounded(.towardZero))
        scrollRemX -= Double(ix)
        scrollRemY -= Double(iy)
        guard ix != 0 || iy != 0 else { return }
        guard let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: iy, wheel2: ix, wheel3: 0) else { return }
        e.post(tap: .cghidEventTap)
    }

    /// Keeps the cursor on a connected display.
    private func clampToDisplays(_ p: CGPoint, from current: CGPoint) -> CGPoint {
        let displays = activeDisplayBounds()
        if displays.isEmpty || displays.contains(where: { $0.contains(p) }) { return p }

        // Try sliding along one axis (lets the cursor glide along an edge).
        let slideX = CGPoint(x: p.x, y: current.y)
        if displays.contains(where: { $0.contains(slideX) }) { return slideX }
        let slideY = CGPoint(x: current.x, y: p.y)
        if displays.contains(where: { $0.contains(slideY) }) { return slideY }

        // Otherwise clamp into the display the cursor is currently on.
        let screen = displays.first(where: { $0.contains(current) }) ?? displays[0]
        return CGPoint(x: min(max(p.x, screen.minX), screen.maxX - 1),
                       y: min(max(p.y, screen.minY), screen.maxY - 1))
    }

    private func activeDisplayBounds() -> [CGRect] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { CGDisplayBounds($0) }
    }

    // MARK: Keyboard

    /// Types arbitrary text (layout-independent) using Unicode keyboard events.
    func typeText(_ text: String) {
        for ch in text {
            switch ch {
            case "\n", "\r": tapKey(code: KeyMap.named["return"]!, flags: [])
            case "\t": tapKey(code: KeyMap.named["tab"]!, flags: [])
            case "\u{8}": tapKey(code: KeyMap.named["backspace"]!, flags: [])
            default: typeUnicode(String(ch))
            }
        }
    }

    private func typeUnicode(_ s: String) {
        let utf16 = Array(s.utf16)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) else { return }
        down.flags = []
        up.flags = []
        down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    /// Presses a named key ("return", "f5", "left", …) or a single character, with modifiers.
    func pressKey(_ key: String, modifiers: Set<String>) {
        let lower = key.lowercased()
        if let code = KeyMap.named[lower] {
            tapKey(code: code, flags: KeyMap.flags(for: modifiers).union(KeyMap.implicitFlags(for: code)), modifiers: modifiers)
        } else if modifiers.isEmpty {
            // Plain characters are typed as Unicode so any keyboard layout works.
            typeText(key)
        } else if key.count == 1, let c = key.first {
            // Shortcut such as Cmd+C: resolve to a US-layout key code.
            var mods = modifiers
            var base = Character(c.lowercased())
            if let b = KeyMap.shiftedSymbolBase[c] {
                base = b
                mods.insert("shift")
            } else if c.isUppercase {
                mods.insert("shift")
            }
            if let code = KeyMap.ascii[base] {
                tapKey(code: code, flags: KeyMap.flags(for: mods), modifiers: mods)
            } else {
                typeText(key)
            }
        } else {
            typeText(key)
        }
    }

    private func tapKey(code: CGKeyCode, flags: CGEventFlags, modifiers: Set<String> = []) {
        // Press modifier keys explicitly so system shortcuts (Mission Control, Spaces, …) see them.
        let modCodes = KeyMap.modifierKeyCodes(for: modifiers)
        var held: CGEventFlags = []
        for (mcode, mflag) in modCodes {
            held.insert(mflag)
            if let e = CGEvent(keyboardEventSource: source, virtualKey: mcode, keyDown: true) {
                e.flags = held
                e.post(tap: .cghidEventTap)
            }
        }

        if let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }

        for (mcode, mflag) in modCodes.reversed() {
            held.remove(mflag)
            if let e = CGEvent(keyboardEventSource: source, virtualKey: mcode, keyDown: false) {
                e.flags = held
                e.post(tap: .cghidEventTap)
            }
        }
    }

    // MARK: Media / system-defined keys

    func mediaKey(_ name: String) {
        let map: [String: Int32] = [
            "volup": 0, "voldown": 1, "brightup": 2, "brightdown": 3, "mute": 7,
            "play": 16, "next": 17, "prev": 18, "fast": 19, "rewind": 20,
            "illumup": 21, "illumdown": 22,
        ]
        guard let key = map[name] else { return }
        postSystemKey(key, down: true)
        postSystemKey(key, down: false)
    }

    private func postSystemKey(_ key: Int32, down: Bool) {
        let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
        let data1 = Int((key << 16) | ((down ? 0xA : 0xB) << 8))
        let ev = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                                    timestamp: 0, windowNumber: 0, context: nil,
                                    subtype: 8, data1: data1, data2: -1)
        ev?.cgEvent?.post(tap: .cghidEventTap)
    }
}
