import Foundation
import AppKit

enum SystemActions {
    // MARK: Apps

    /// Sends the Dock's apps (marked running or not) plus other running apps.
    static func sendAppList(to session: Session) {
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let runningPaths = Set(running.compactMap { $0.bundleURL?.standardizedFileURL.path })

        var dock: [[String: Any]] = []
        var dockPaths = Set<String>()
        // Finder is always first in the Dock.
        let finderPath = "/System/Library/CoreServices/Finder.app"
        for path in [finderPath] + dockAppPaths() where !dockPaths.contains(path) {
            guard FileManager.default.fileExists(atPath: path) else { continue }
            dockPaths.insert(path)
            dock.append(appEntry(path: path, running: runningPaths.contains(path)))
        }

        var others: [[String: Any]] = []
        for app in running {
            guard let path = app.bundleURL?.standardizedFileURL.path, !dockPaths.contains(path) else { continue }
            others.append(appEntry(path: path, running: true, name: app.localizedName))
        }

        session.send(["t": "apps", "dock": dock, "other": others])
    }

    private static func appEntry(path: String, running: Bool, name: String? = nil) -> [String: Any] {
        let displayName = name ?? FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
        return [
            "id": path,
            "name": displayName,
            "running": running,
            "icon": IconCache.shared.base64Icon(forPath: path, size: 64),
        ]
    }

    /// Reads the user's Dock layout from com.apple.dock preferences.
    private static func dockAppPaths() -> [String] {
        guard let items = CFPreferencesCopyAppValue("persistent-apps" as CFString, "com.apple.dock" as CFString) as? [[String: Any]] else {
            return []
        }
        return items.compactMap { item in
            guard let tile = item["tile-data"] as? [String: Any],
                  let file = tile["file-data"] as? [String: Any],
                  let urlString = file["_CFURLString"] as? String else { return nil }
            let url = URL(string: urlString) ?? URL(fileURLWithPath: urlString)
            return url.standardizedFileURL.path
        }
    }

    static func openApp(path: String) {
        let url = URL(fileURLWithPath: path)
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in }
    }

    static func openURL(_ string: String) {
        var s = string.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.contains("://") { s = "https://" + s }
        guard let url = URL(string: s), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Clipboard

    static func setClipboard(_ s: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(s, forType: .string)
    }

    static func getClipboard() -> String {
        NSPasteboard.general.string(forType: .string) ?? ""
    }

    // MARK: System / power

    static func perform(_ action: String) {
        let input = InputController.shared
        switch action {
        case "sleep":
            run("/usr/bin/pmset", ["sleepnow"])
        case "displaysleep":
            run("/usr/bin/pmset", ["displaysleepnow"])
        case "lock":
            input.pressKey("q", modifiers: ["ctrl", "cmd"])
        case "logout":
            appleScript("tell application \"System Events\" to log out")
        case "restart":
            appleScript("tell application \"System Events\" to restart")
        case "shutdown":
            appleScript("tell application \"System Events\" to shut down")
        case "missioncontrol":
            if !openSystemApp(["Mission Control"]) { input.pressKey("up", modifiers: ["ctrl"]) }
        case "appexpose":
            input.pressKey("down", modifiers: ["ctrl"])
        case "launchpad":
            // macOS 26 replaced Launchpad with the Apps app.
            _ = openSystemApp(["Launchpad", "Apps"])
        case "desktop":
            input.pressKey("f11", modifiers: [])
        case "appswitcher":
            input.pressKey("tab", modifiers: ["cmd"])
        case "spaceleft":
            input.pressKey("left", modifiers: ["ctrl"])
        case "spaceright":
            input.pressKey("right", modifiers: ["ctrl"])
        case "spotlight":
            input.pressKey("space", modifiers: ["cmd"])
        default:
            break
        }
    }

    @discardableResult
    private static func openSystemApp(_ names: [String]) -> Bool {
        for name in names {
            for dir in ["/System/Applications", "/Applications", "/System/Applications/Utilities"] {
                let path = "\(dir)/\(name).app"
                if FileManager.default.fileExists(atPath: path) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                    return true
                }
            }
        }
        return false
    }

    private static func run(_ path: String, _ args: [String]) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
    }

    private static func appleScript(_ source: String) {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if let error { NSLog("Synco AppleScript error: \(error)") }
    }
}

final class IconCache {
    static let shared = IconCache()
    private var cache: [String: String] = [:]

    func base64Icon(forPath path: String, size: CGFloat) -> String {
        let key = "\(path)#\(Int(size))"
        if let hit = cache[key] { return hit }
        let image = NSWorkspace.shared.icon(forFile: path)
        let encoded = Self.pngBase64(image, size: size) ?? ""
        cache[key] = encoded
        return encoded
    }

    static func pngBase64(_ image: NSImage, size: CGFloat) -> String? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])?.base64EncodedString()
    }
}
