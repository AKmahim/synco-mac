import Foundation

/// Maps protocol messages to actions on this Mac.
/// See PROTOCOL.md in the repository root for the message reference.
enum CommandHandler {
    static func handle(type: String, msg: [String: Any], session: Session) {
        let input = InputController.shared

        switch type {
        case "m": // relative mouse move
            input.moveMouse(dx: num(msg["x"]), dy: num(msg["y"]))

        case "b": // mouse button
            let button = MouseButton(rawValue: msg["b"] as? String ?? "l") ?? .left
            let action = msg["a"] as? String ?? "click"
            let clickCount = (msg["n"] as? NSNumber)?.int64Value
            input.mouseButton(button, action: action, modifiers: mods(msg), clickCount: clickCount)

        case "s": // scroll
            input.scroll(dx: num(msg["x"]), dy: num(msg["y"]))

        case "txt": // literal text
            if let s = msg["s"] as? String { input.typeText(s) }

        case "k": // single key, optionally with modifiers
            if let k = msg["k"] as? String { input.pressKey(k, modifiers: mods(msg)) }

        case "media":
            if let k = msg["k"] as? String { input.mediaKey(k) }

        case "apps":
            SystemActions.sendAppList(to: session)

        case "open":
            if let path = msg["id"] as? String { SystemActions.openApp(path: path) }

        case "url":
            if let u = msg["u"] as? String { SystemActions.openURL(u) }

        case "sys":
            if let a = msg["a"] as? String { SystemActions.perform(a) }

        case "clip.set":
            if let s = msg["s"] as? String { SystemActions.setClipboard(s) }

        case "clip.get":
            session.send(["t": "clip", "s": SystemActions.getClipboard()])

        case "focus":
            FocusWatcher.shared.sendCurrent(to: session)

        case "ping":
            session.send(["t": "pong"])

        default:
            break
        }
    }

    private static func num(_ v: Any?) -> Double {
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let n = v as? NSNumber { return n.doubleValue }
        return 0
    }

    private static func mods(_ msg: [String: Any]) -> Set<String> {
        Set((msg["m"] as? [String] ?? []).map { $0.lowercased() })
    }
}
