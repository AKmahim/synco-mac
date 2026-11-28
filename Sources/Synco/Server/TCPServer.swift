import Foundation
import Network

/// Wi-Fi transport: newline-delimited JSON over TCP, advertised over Bonjour.
final class TCPServer {
    private var listener: NWListener?

    func start() {
        let params = NWParameters.tcp
        if let tcpOptions = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcpOptions.noDelay = true
            tcpOptions.enableKeepalive = true
            tcpOptions.keepaliveIdle = 10
        }
        params.allowLocalEndpointReuse = true

        guard let port = NWEndpoint.Port(rawValue: SyncoProtocol.tcpPort),
              let listener = try? NWListener(using: params, on: port) else {
            AppModel.shared.wifiStatus = "Could not open port \(SyncoProtocol.tcpPort)"
            return
        }

        if !AppModel.shared.silentMode {
            listener.service = NWListener.Service(name: AppModel.shared.computerName,
                                                  type: SyncoProtocol.bonjourType)
        }

        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                AppModel.shared.wifiStatus = AppModel.shared.silentMode
                    ? "Listening (silent) on port \(SyncoProtocol.tcpPort)"
                    : "Listening on port \(SyncoProtocol.tcpPort)"
            case .failed(let err):
                AppModel.shared.wifiStatus = "Error: \(err.localizedDescription)"
                // Retry after a short pause (e.g. network change).
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.restart() }
            default:
                break
            }
        }

        listener.serviceRegistrationUpdateHandler = { change in
            switch change {
            case .add(let endpoint):
                NSLog("Synco: Bonjour registered \(endpoint)")
                AppModel.shared.wifiStatus = "Listening on port \(SyncoProtocol.tcpPort) · discoverable"
            case .remove(let endpoint):
                NSLog("Synco: Bonjour removed \(endpoint)")
            @unknown default:
                break
            }
        }

        listener.newConnectionHandler = { conn in
            TCPClient(connection: conn).start()
        }

        listener.start(queue: .main)
        self.listener = listener
    }

    func restart() {
        listener?.cancel()
        listener = nil
        // Give the OS a moment to release the port.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.start() }
    }
}

extension NWEndpoint {
    /// "192.168.1.20" for a host:port endpoint (interface scope and IPv4-mapped prefix removed).
    var displayHost: String {
        if case let .hostPort(host, _) = self {
            var s = "\(host)"
            if let pct = s.firstIndex(of: "%") { s = String(s[..<pct]) } // strip interface scope
            if s.hasPrefix("::ffff:") { s = String(s.dropFirst(7)) }
            return s
        }
        return "\(self)"
    }
}

final class TCPClient: ClientConnection {
    private let connection: NWConnection
    private var buffer = LineBuffer()
    private var session: Session?
    private var closed = false

    let transportName = "Wi-Fi"
    var remoteAddress: String { connection.endpoint.displayHost }

    init(connection: NWConnection) {
        self.connection = connection
    }

    func start() {
        let session = Session(connection: self)
        self.session = session
        ServerHub.shared.add(session)

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.finish()
            default:
                break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                for line in self.buffer.append(data) {
                    self.session?.receive(line: line)
                }
            }
            if isComplete || error != nil {
                self.close()
            } else {
                self.receive()
            }
        }
    }

    func sendLine(_ line: String) {
        guard !closed, let data = (line + "\n").data(using: .utf8) else { return }
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    func close() {
        connection.cancel()
        finish()
    }

    private func finish() {
        guard !closed else { return }
        closed = true
        if let session { ServerHub.shared.remove(session) }
        session = nil // break the Session <-> TCPClient reference cycle
    }
}
