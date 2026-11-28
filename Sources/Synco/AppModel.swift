import Foundation
import AppKit
import ServiceManagement
import ApplicationServices
import SystemConfiguration

enum QRKind: String, Identifiable {
    case android, web
    var id: String { rawValue }
}

struct ClientInfo: Identifiable, Equatable {
    let id: UUID
    let name: String
    let transport: String
    let address: String
}

/// App-wide observable state and persisted preferences. Main thread only.
final class AppModel: ObservableObject {
    static let shared = AppModel()

    private let defaults = UserDefaults.standard

    let computerName: String = Host.current().localizedName ?? "Mac"

    @Published var requireAuth: Bool {
        didSet { defaults.set(requireAuth, forKey: "requireAuth") }
    }
    @Published var connectionCode: String {
        didSet { defaults.set(connectionCode, forKey: "connectionCode") }
    }
    @Published var silentMode: Bool {
        didSet {
            defaults.set(silentMode, forKey: "silentMode")
            if oldValue != silentMode { ServerHub.shared.updateAdvertising() }
        }
    }
    @Published var recentDevice: String {
        didSet { defaults.set(recentDevice, forKey: "recentDevice") }
    }
    @Published var launchAtLogin: Bool = false
    /// Which pairing QR code the Preferences window is showing, if any.
    @Published var qrSheet: QRKind?

    @Published var clients: [ClientInfo] = []
    @Published var ipAddress: String = NetworkInfo.primaryIPv4() ?? "No network"
    /// Bonjour name, e.g. "Mahims-MacBook-Air.local". Unlike the IP it doesn't change when
    /// the router hands out a new address, so it's what the iPhone home-screen app is bound to.
    @Published var bonjourHost: String? = NetworkInfo.bonjourHostName()
    @Published var wifiStatus: String = "Starting…"
    @Published var bluetoothStatus: String = "Starting…"
    @Published var webStatus: String = "Starting…"
    @Published var accessibilityGranted: Bool = AXIsProcessTrusted()

    private var pollTimer: Timer?

    private init() {
        defaults.register(defaults: ["requireAuth": true, "silentMode": false])
        requireAuth = defaults.bool(forKey: "requireAuth")
        silentMode = defaults.bool(forKey: "silentMode")
        recentDevice = defaults.string(forKey: "recentDevice") ?? "None"
        connectionCode = defaults.string(forKey: "connectionCode") ?? AppModel.randomCode()
        defaults.set(connectionCode, forKey: "connectionCode")
        launchAtLogin = SMAppService.mainApp.status == .enabled

        // IP address and permission state can change while running.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let ip = NetworkInfo.primaryIPv4() ?? "No network"
            if ip != self.ipAddress { self.ipAddress = ip }
            let host = NetworkInfo.bonjourHostName()
            if host != self.bonjourHost { self.bonjourHost = host }
            let ax = AXIsProcessTrusted()
            if ax != self.accessibilityGranted { self.accessibilityGranted = ax }
        }
    }

    static func randomCode() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }

    func generateNewCode() {
        connectionCode = AppModel.randomCode()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Synco: launch at login failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        accessibilityGranted = AXIsProcessTrustedWithOptions(options)
        if !accessibilityGranted,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Address of the web app for iPhone / iPad, using the Bonjour name so it keeps working
    /// after the Mac's IP changes. The code is included so the home-screen app can connect
    /// without typing it.
    var webAppURL: String { webAppURL(host: bonjourHost ?? ipAddress, includeCode: true) }

    func webAppURL(host: String, includeCode: Bool) -> String {
        var c = URLComponents()
        c.scheme = "http"
        c.host = host
        c.port = Int(WebServer.httpPort)
        c.path = "/"
        if includeCode && requireAuth { c.queryItems = [URLQueryItem(name: "code", value: connectionCode)] }
        var url = c.string ?? ""
        if !includeCode, url.hasSuffix("/") { url.removeLast() }
        return url
    }

    /// Payload encoded in the pairing QR code; the Android app parses this.
    var pairingURL: String {
        var c = URLComponents()
        c.scheme = "synco"
        c.host = "connect"
        var items = [
            URLQueryItem(name: "host", value: ipAddress),
            URLQueryItem(name: "port", value: String(SyncoProtocol.tcpPort)),
            URLQueryItem(name: "name", value: computerName),
        ]
        if requireAuth { items.append(URLQueryItem(name: "code", value: connectionCode)) }
        c.queryItems = items
        return c.string ?? ""
    }
}

enum NetworkInfo {
    /// The Mac's Bonjour host name ("Mahims-MacBook-Air.local"), as set in
    /// System Settings → General → Sharing → Local hostname.
    static func bonjourHostName() -> String? {
        guard let name = SCDynamicStoreCopyLocalHostName(nil) as String?, !name.isEmpty else { return nil }
        return name + ".local"
    }

    /// The IPv4 address of the first active Wi-Fi/Ethernet interface (en0, en1, …).
    static func primaryIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var candidates: [(String, String)] = []
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(ptr.pointee.ifa_flags)
            guard let addr = ptr.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let name = String(cString: ptr.pointee.ifa_name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                candidates.append((name, String(cString: host)))
            }
        }
        return (candidates.first { $0.0.hasPrefix("en") } ?? candidates.first)?.1
    }
}
