import Foundation
import Network

/// Serves the Synco web app (PWA) for iPhone / iPad and accepts its WebSocket connections.
///
///  - HTTP on port 47391 serves the static files in `Resources/web` (index.html, JS, CSS, icons).
///  - WebSocket on port 47392 carries the same JSON messages as the TCP/BLE transports,
///    one message per WebSocket text frame.
final class WebServer {
    static let httpPort: UInt16 = 47391
    static let wsPort: UInt16 = 47392

    private var httpListener: NWListener?
    private var wsListener: NWListener?
    private var httpReady = false
    private var wsReady = false

    /// Folder holding index.html etc. Inside the .app bundle it's Resources/web;
    /// when running from `swift run` it falls back to the source tree (mac/Web).
    static let webRoot: URL = {
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("web"),
           FileManager.default.fileExists(atPath: bundled.appendingPathComponent("index.html").path) {
            return bundled
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Server
            .deletingLastPathComponent() // Synco
            .deletingLastPathComponent() // Sources
            .deletingLastPathComponent() // mac
            .appendingPathComponent("Web")
    }()

    func start() {
        startHTTP()
        startWebSocket()
    }

    private func updateStatus() {
        let model = AppModel.shared
        if httpReady && wsReady {
            model.webStatus = "Serving on port \(Self.httpPort)"
        } else if httpListener == nil || wsListener == nil {
            model.webStatus = "Could not open ports \(Self.httpPort)/\(Self.wsPort)"
        } else {
            model.webStatus = "Starting…"
        }
    }

    // MARK: HTTP (static files)

    private func startHTTP() {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let port = NWEndpoint.Port(rawValue: Self.httpPort),
              let listener = try? NWListener(using: params, on: port) else {
            updateStatus()
            return
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready: self.httpReady = true
            case .failed:
                self.httpReady = false
                self.httpListener?.cancel()
                self.httpListener = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.startHTTP() }
            default: break
            }
            self.updateStatus()
        }
        listener.newConnectionHandler = { conn in
            HTTPConnection(connection: conn, root: Self.webRoot).start()
        }
        listener.start(queue: .main)
        httpListener = listener
    }

    // MARK: WebSocket

    private func startWebSocket() {
        let params = NWParameters.tcp
        if let tcpOptions = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcpOptions.noDelay = true
        }
        let ws = NWProtocolWebSocket.Options()
        ws.autoReplyPing = true
        ws.maximumMessageSize = 4 * 1024 * 1024
        params.defaultProtocolStack.applicationProtocols.insert(ws, at: 0)
        params.allowLocalEndpointReuse = true

        guard let port = NWEndpoint.Port(rawValue: Self.wsPort),
              let listener = try? NWListener(using: params, on: port) else {
            updateStatus()
            return
        }
        listener.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready: self.wsReady = true
            case .failed:
                self.wsReady = false
                self.wsListener?.cancel()
                self.wsListener = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.startWebSocket() }
            default: break
            }
            self.updateStatus()
        }
        listener.newConnectionHandler = { conn in
            WebSocketClient(connection: conn).start()
        }
        listener.start(queue: .main)
        wsListener = listener
    }
}

// MARK: - Minimal static-file HTTP server

/// Handles one HTTP/1.1 request (GET/HEAD) and closes the connection.
private final class HTTPConnection {
    private let connection: NWConnection
    private let root: URL
    private var buffer = Data()

    init(connection: NWConnection, root: URL) {
        self.connection = connection
        self.root = root.standardizedFileURL
    }

    func start() {
        connection.start(queue: .main)
        receive()
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { data, _, isComplete, error in
            if let data { self.buffer.append(data) }
            if let end = self.buffer.range(of: Data("\r\n\r\n".utf8)) {
                self.respond(to: self.buffer[..<end.lowerBound])
            } else if isComplete || error != nil || self.buffer.count > 32 * 1024 {
                self.connection.cancel()
            } else {
                self.receive()
            }
        }
    }

    private func respond(to head: Data) {
        let requestLine = String(decoding: head, as: UTF8.self).components(separatedBy: "\r\n").first ?? ""
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return send(status: "400 Bad Request", body: Data("Bad request".utf8), type: "text/plain") }
        let method = String(parts[0])
        guard method == "GET" || method == "HEAD" else {
            return send(status: "405 Method Not Allowed", body: Data(), type: "text/plain")
        }

        var path = String(parts[1])
        if let q = path.firstIndex(where: { $0 == "?" || $0 == "#" }) { path = String(path[..<q]) }
        path = path.removingPercentEncoding ?? path
        if path.hasSuffix("/") { path += "index.html" }

        let file = root.appendingPathComponent(String(path.drop(while: { $0 == "/" }))).standardizedFileURL
        // Only ever serve files inside the web root.
        guard file.path.hasPrefix(root.path + "/"),
              let body = try? Data(contentsOf: file) else {
            return send(status: "404 Not Found", body: Data("Not found".utf8), type: "text/plain")
        }
        send(status: "200 OK", body: method == "HEAD" ? Data() : body,
             type: Self.contentType(for: file.pathExtension), length: body.count)
    }

    private func send(status: String, body: Data, type: String, length: Int? = nil) {
        let header = [
            "HTTP/1.1 \(status)",
            "Content-Type: \(type)",
            "Content-Length: \(length ?? body.count)",
            // Always revalidate so a Synco update reaches the phone right away.
            "Cache-Control: no-cache",
            "X-Content-Type-Options: nosniff",
            "Connection: close",
            "", "",
        ].joined(separator: "\r\n")
        var out = Data(header.utf8)
        out.append(body)
        connection.send(content: out, completion: .contentProcessed { _ in
            self.connection.cancel()
        })
    }

    private static func contentType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/manifest+json"
        case "png": return "image/png"
        case "svg": return "image/svg+xml"
        case "ico": return "image/x-icon"
        default: return "application/octet-stream"
        }
    }
}

// MARK: - WebSocket transport

final class WebSocketClient: ClientConnection {
    private let connection: NWConnection
    private var session: Session?
    private var closed = false

    let transportName = "Web"
    var remoteAddress: String { connection.endpoint.displayHost }

    init(connection: NWConnection) {
        self.connection = connection
    }

    func start() {
        let s = Session(connection: self)
        session = s
        ServerHub.shared.add(s)

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.finish()
            default: break
            }
        }
        connection.start(queue: .main)
        receive()
    }

    private func receive() {
        connection.receiveMessage { [weak self] data, context, _, error in
            guard let self else { return }
            if let error {
                NSLog("Synco web socket error: \(error)")
                self.close()
                return
            }
            let metadata = context?.protocolMetadata(definition: NWProtocolWebSocket.definition) as? NWProtocolWebSocket.Metadata
            if metadata?.opcode == .close || (data == nil && context == nil) {
                self.close()
                return
            }
            if let data, !data.isEmpty {
                for line in String(decoding: data, as: UTF8.self).split(separator: "\n") where !line.isEmpty {
                    self.session?.receive(line: String(line))
                }
            }
            self.receive()
        }
    }

    func sendLine(_ line: String) {
        guard !closed else { return }
        let metadata = NWProtocolWebSocket.Metadata(opcode: .text)
        let context = NWConnection.ContentContext(identifier: "text", metadata: [metadata])
        connection.send(content: Data(line.utf8), contentContext: context, isComplete: true,
                        completion: .contentProcessed { _ in })
    }

    func close() {
        connection.cancel()
        finish()
    }

    private func finish() {
        guard !closed else { return }
        closed = true
        if let session { ServerHub.shared.remove(session) }
        session = nil
    }
}
