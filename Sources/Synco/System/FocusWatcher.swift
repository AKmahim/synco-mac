import Foundation
import AppKit
import ApplicationServices

/// Tracks the frontmost app and its focused window title, and pushes changes to phones
/// (shown in the bar at the top of the remote screen).
final class FocusWatcher {
    static let shared = FocusWatcher()

    private var timer: Timer?
    private var last: (app: String, title: String, path: String) = ("", "", "")

    func start() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.check() }

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.check()
        }
    }

    private func current() -> (app: String, title: String, path: String) {
        guard let app = NSWorkspace.shared.frontmostApplication else { return ("", "", "") }
        let name = app.localizedName ?? ""
        let path = app.bundleURL?.path ?? ""
        return (name, windowTitle(pid: app.processIdentifier) ?? "", path)
    }

    private func windowTitle(pid: pid_t) -> String? {
        guard AXIsProcessTrusted() else { return nil }
        let axApp = AXUIElementCreateApplication(pid)
        var window: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axApp, kAXFocusedWindowAttribute as CFString, &window) == .success,
              let window, CFGetTypeID(window) == AXUIElementGetTypeID() else { return nil }
        var title: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window as! AXUIElement, kAXTitleAttribute as CFString, &title) == .success else { return nil }
        return title as? String
    }

    private func check() {
        guard ServerHub.shared.hasAuthenticatedClients else { return }
        let now = current()
        guard now != last else { return }
        last = now
        ServerHub.shared.broadcast(message(for: now))
    }

    func sendCurrent(to session: Session) {
        let now = current()
        last = now
        session.send(message(for: now))
    }

    private func message(for f: (app: String, title: String, path: String)) -> [String: Any] {
        [
            "t": "focus",
            "app": f.app,
            "title": f.title,
            "icon": f.path.isEmpty ? "" : IconCache.shared.base64Icon(forPath: f.path, size: 48),
            "ax": AXIsProcessTrusted(),
        ]
    }
}
