import Foundation
import AppKit
import ApplicationServices

/// A transport-level connection (TCP socket or BLE central).
protocol ClientConnection: AnyObject {
    var transportName: String { get }
    var remoteAddress: String { get }
    func sendLine(_ line: String)
    func close()
}

/// One connected phone. Handles authentication and dispatches commands.
final class Session {
    let id = UUID()
    let connection: ClientConnection
    private(set) var authenticated = false
    private(set) var deviceName = "Device"
    let connectedAt = Date()

    init(connection: ClientConnection) {
        self.connection = connection
    }

    func send(_ dict: [String: Any]) {
        if let s = JSON.encode(dict) { connection.sendLine(s) }
    }

    func receive(line: String) {
        guard let msg = JSON.decode(line), let type = msg["t"] as? String else { return }

        if !authenticated {
            switch type {
            case "hello": handleHello(msg)
            case "ping": send(["t": "pong"])
            case "probe":
                // Unauthenticated discovery (used by the phone's subnet scan when Bonjour is unavailable).
                send(["t": "info", "name": AppModel.shared.computerName, "auth": AppModel.shared.requireAuth, "os": "macOS"])
            default: break // ignore everything until authenticated
            }
            return
        }
        CommandHandler.handle(type: type, msg: msg, session: self)
    }

    private func handleHello(_ msg: [String: Any]) {
        deviceName = (msg["name"] as? String)?.trimmingCharacters(in: .whitespaces).nonEmpty ?? "Device"
        let model = AppModel.shared
        if model.requireAuth {
            let code = (msg["code"] as? String ?? "").filter(\.isNumber)
            guard code == model.connectionCode else {
                send(["t": "auth", "ok": false, "reason": code.isEmpty ? "required" : "wrong"])
                // Give the message time to flush before dropping the link.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.connection.close()
                }
                return
            }
        }
        authenticated = true
        send([
            "t": "welcome",
            "name": model.computerName,
            "os": "macOS",
            "v": SyncoProtocol.version,
            "ax": AXIsProcessTrusted(),
        ])
        ServerHub.shared.sessionAuthenticated(self)
        FocusWatcher.shared.sendCurrent(to: self)
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
