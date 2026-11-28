import SwiftUI
import AppKit

@main
struct SyncoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent()
                .environmentObject(model)
        } label: {
            if let tray = Self.trayImage {
                Image(nsImage: tray)
            } else {
                Image(systemName: model.clients.isEmpty ? "cursorarrow.rays" : "cursorarrow.click.2")
            }
        }
    }

    /// Menu-bar template image (black mark; macOS tints it for light / dark menu bars).
    private static let trayImage: NSImage? = {
        guard let url = Bundle.main.url(forResource: "Tray", withExtension: "png"),
              let image = NSImage(contentsOf: url) else { return nil }
        image.size = NSSize(width: 22, height: 22)
        image.isTemplate = true
        return image
    }()
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    static private(set) weak var shared: AppDelegate?
    private var prefsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppDelegate.shared = self
        ServerHub.shared.start()
        showPreferences()
        if !AppModel.shared.accessibilityGranted {
            // Ask once on launch; the Preferences window also offers a button.
            AppModel.shared.requestAccessibility()
        }
    }

    /// Double-clicking the app while it's already running brings Preferences back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPreferences()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false // keep serving from the menu bar
    }

    func showPreferences() {
        if prefsWindow == nil {
            let host = NSHostingController(rootView: PreferencesView().environmentObject(AppModel.shared))
            let window = NSWindow(contentViewController: host)
            window.title = "Synco"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = Palette.nsBase
            window.isReleasedWhenClosed = false
            window.center()
            prefsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        prefsWindow?.makeKeyAndOrderFront(nil)
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        Text("\(model.computerName) — \(model.ipAddress)")
        if !model.accessibilityGranted {
            Button("⚠︎ Grant Accessibility Access…") { model.requestAccessibility() }
        }
        Divider()
        if model.clients.isEmpty {
            Text("No devices connected")
        } else {
            ForEach(model.clients) { c in
                Text("\(c.name) · \(c.transport)")
            }
            Button("Disconnect All") { ServerHub.shared.disconnectAll() }
        }
        Divider()
        Button("Preferences…") { AppDelegate.shared?.showPreferences() }
            .keyboardShortcut(",")
        Button("Quit Synco") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
