import Foundation

/// Owns both transports and the list of live sessions. Everything runs on the main queue.
final class ServerHub {
    static let shared = ServerHub()

    let tcp = TCPServer()
    let ble = BLEServer()
    let web = WebServer()
    private(set) var sessions: [UUID: Session] = [:]

    func start() {
        tcp.start()
        ble.start()
        web.start()
        FocusWatcher.shared.start()
    }

    /// Called when Silent Mode is toggled.
    func updateAdvertising() {
        tcp.restart()
        ble.updateAdvertising()
    }

    func add(_ session: Session) {
        sessions[session.id] = session
    }

    func remove(_ session: Session) {
        guard sessions.removeValue(forKey: session.id) != nil else { return }
        publishClients()
        InputController.shared.releaseAllButtons()
    }

    func sessionAuthenticated(_ session: Session) {
        let model = AppModel.shared
        model.recentDevice = "\(session.deviceName) (\(session.connection.remoteAddress))"
        publishClients()
    }

    func broadcast(_ dict: [String: Any]) {
        guard let line = JSON.encode(dict) else { return }
        for s in sessions.values where s.authenticated {
            s.connection.sendLine(line)
        }
    }

    var hasAuthenticatedClients: Bool {
        sessions.values.contains { $0.authenticated }
    }

    func disconnectAll() {
        for s in sessions.values { s.connection.close() }
    }

    private func publishClients() {
        AppModel.shared.clients = sessions.values
            .filter(\.authenticated)
            .sorted { $0.connectedAt < $1.connectedAt }
            .map { ClientInfo(id: $0.id, name: $0.deviceName, transport: $0.connection.transportName, address: $0.connection.remoteAddress) }
    }
}
