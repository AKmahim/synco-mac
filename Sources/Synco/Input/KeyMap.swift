import CoreGraphics

/// macOS virtual key codes (from HIToolbox/Events.h).
enum KeyMap {
    static let named: [String: CGKeyCode] = [
        "return": 36, "enter": 36, "tab": 48, "space": 49,
        "backspace": 51, "delete": 117, "forwarddelete": 117,
        "escape": 53, "esc": 53,
        "left": 123, "right": 124, "down": 125, "up": 126,
        "home": 115, "end": 119, "pageup": 116, "pagedown": 121,
        "insert": 114, "help": 114,
        "capslock": 57,
        "f1": 122, "f2": 120, "f3": 99, "f4": 118, "f5": 96, "f6": 97,
        "f7": 98, "f8": 100, "f9": 101, "f10": 109, "f11": 103, "f12": 111,
        "f13": 105, "f14": 107, "f15": 113, "f16": 106, "f17": 64, "f18": 79, "f19": 80, "f20": 90,
        // Numeric keypad
        "kp0": 82, "kp1": 83, "kp2": 84, "kp3": 85, "kp4": 86,
        "kp5": 87, "kp6": 88, "kp7": 89, "kp8": 91, "kp9": 92,
        "kpdot": 65, "kpmul": 67, "kpplus": 69, "kpclear": 71, "kpdiv": 75,
        "kpenter": 76, "kpminus": 78, "kpequals": 81,
        // Modifier keys pressed on their own
        "cmd": 55, "shift": 56, "option": 58, "ctrl": 59, "fn": 63,
        "rcmd": 54, "rshift": 60, "roption": 61, "rctrl": 62,
    ]

    /// ANSI (US) layout positions, used for shortcuts like Cmd+C.
    static let ascii: [Character: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44,
        "n": 45, "m": 46, ".": 47, "`": 50, " ": 49,
    ]

    /// Shifted symbols on a US keyboard, mapped to their unshifted key.
    static let shiftedSymbolBase: [Character: Character] = [
        "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8",
        "(": "9", ")": "0", "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\",
        ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
    ]

    static func flags(for modifiers: Set<String>) -> CGEventFlags {
        var f: CGEventFlags = []
        for m in modifiers {
            switch m {
            case "cmd", "command", "meta": f.insert(.maskCommand)
            case "shift": f.insert(.maskShift)
            case "option", "alt", "opt": f.insert(.maskAlternate)
            case "ctrl", "control": f.insert(.maskControl)
            case "fn": f.insert(.maskSecondaryFn)
            default: break
            }
        }
        return f
    }

    /// Flags a real keyboard sets for arrow / function keys. System shortcuts
    /// (e.g. Ctrl+Up for Mission Control) only fire when these are present.
    static func implicitFlags(for code: CGKeyCode) -> CGEventFlags {
        switch code {
        case 123, 124, 125, 126:
            return [.maskNumericPad, .maskSecondaryFn]
        case 115, 119, 116, 121, 117, 114,
             122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111:
            return [.maskSecondaryFn]
        case 65, 67, 69, 71, 75, 76, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92:
            return [.maskNumericPad]
        default:
            return []
        }
    }

    /// Physical modifier keys to press around a shortcut, in a stable order.
    static func modifierKeyCodes(for modifiers: Set<String>) -> [(CGKeyCode, CGEventFlags)] {
        var result: [(CGKeyCode, CGEventFlags)] = []
        if modifiers.contains("ctrl") || modifiers.contains("control") { result.append((59, .maskControl)) }
        if modifiers.contains("option") || modifiers.contains("alt") || modifiers.contains("opt") { result.append((58, .maskAlternate)) }
        if modifiers.contains("shift") { result.append((56, .maskShift)) }
        if modifiers.contains("cmd") || modifiers.contains("command") || modifiers.contains("meta") { result.append((55, .maskCommand)) }
        return result
    }
}
