import Foundation
import CoreBluetooth

/// Bluetooth transport: the Mac acts as a BLE peripheral (GATT server).
/// The phone writes newline-delimited JSON to the RX characteristic and
/// receives replies as notifications on the TX characteristic.
final class BLEServer: NSObject, CBPeripheralManagerDelegate {
    private var manager: CBPeripheralManager?
    private var txCharacteristic: CBMutableCharacteristic?
    private var serviceAdded = false

    private var clients: [UUID: BLEClient] = [:]
    /// Notifications waiting for the radio's transmit queue to drain.
    private var outbox: [(data: Data, central: CBCentral)] = []

    func start() {
        manager = CBPeripheralManager(delegate: self, queue: .main)
    }

    func updateAdvertising() {
        guard let manager, manager.state == .poweredOn, serviceAdded else { return }
        manager.stopAdvertising()
        if !AppModel.shared.silentMode {
            manager.startAdvertising([
                CBAdvertisementDataServiceUUIDsKey: [SyncoProtocol.bleService],
                CBAdvertisementDataLocalNameKey: AppModel.shared.computerName,
            ])
        }
    }

    // MARK: Peripheral manager

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        let model = AppModel.shared
        switch peripheral.state {
        case .poweredOn:
            model.bluetoothStatus = "On"
            setUpService()
        case .poweredOff:
            model.bluetoothStatus = "Bluetooth is off"
            dropAllClients()
        case .unauthorized:
            model.bluetoothStatus = "Not allowed. Enable in System Settings > Privacy & Security > Bluetooth"
        case .unsupported:
            model.bluetoothStatus = "Not supported on this Mac"
        default:
            model.bluetoothStatus = "Starting…"
        }
    }

    private func setUpService() {
        guard let manager else { return }
        manager.removeAllServices()
        serviceAdded = false

        let rx = CBMutableCharacteristic(
            type: SyncoProtocol.bleRx,
            properties: [.write, .writeWithoutResponse],
            value: nil,
            permissions: [.writeable]
        )
        let tx = CBMutableCharacteristic(
            type: SyncoProtocol.bleTx,
            properties: [.notify],
            value: nil,
            permissions: [.readable]
        )
        let service = CBMutableService(type: SyncoProtocol.bleService, primary: true)
        service.characteristics = [rx, tx]
        txCharacteristic = tx
        manager.add(service)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if let error {
            AppModel.shared.bluetoothStatus = "Error: \(error.localizedDescription)"
            return
        }
        serviceAdded = true
        updateAdvertising()
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        AppModel.shared.bluetoothStatus = error.map { "Advertising failed: \($0.localizedDescription)" } ?? "On (advertising)"
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        _ = client(for: central)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        // Unsubscribe is the only reliable "disconnected" signal for a peripheral.
        clients[central.identifier]?.close()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for req in requests {
            guard let value = req.value else { continue }
            client(for: req.central).received(value)
        }
        if let first = requests.first {
            peripheral.respond(to: first, withResult: .success)
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        flushOutbox()
    }

    // MARK: Clients

    private func client(for central: CBCentral) -> BLEClient {
        if let c = clients[central.identifier] { return c }
        let c = BLEClient(central: central, server: self)
        clients[central.identifier] = c
        c.start()
        return c
    }

    fileprivate func removeClient(_ id: UUID) {
        clients.removeValue(forKey: id)
        outbox.removeAll { $0.central.identifier == id }
    }

    private func dropAllClients() {
        for c in clients.values { c.close() }
        clients.removeAll()
        outbox.removeAll()
    }

    fileprivate func enqueue(_ data: Data, to central: CBCentral) {
        let chunkSize = max(20, central.maximumUpdateValueLength)
        var offset = 0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            outbox.append((data.subdata(in: offset..<end), central))
            offset = end
        }
        flushOutbox()
    }

    private func flushOutbox() {
        guard let manager, let tx = txCharacteristic else { return }
        while let next = outbox.first {
            if manager.updateValue(next.data, for: tx, onSubscribedCentrals: [next.central]) {
                outbox.removeFirst()
            } else {
                return // wait for peripheralManagerIsReady
            }
        }
    }
}

final class BLEClient: ClientConnection {
    private let central: CBCentral
    private weak var server: BLEServer?
    private var buffer = LineBuffer()
    private var session: Session?

    let transportName = "Bluetooth"
    var remoteAddress: String { "BLE " + central.identifier.uuidString.prefix(8) }

    init(central: CBCentral, server: BLEServer) {
        self.central = central
        self.server = server
    }

    func start() {
        let s = Session(connection: self)
        session = s
        ServerHub.shared.add(s)
    }

    func received(_ data: Data) {
        for line in buffer.append(data) {
            session?.receive(line: line)
        }
    }

    func sendLine(_ line: String) {
        guard let data = (line + "\n").data(using: .utf8) else { return }
        server?.enqueue(data, to: central)
    }

    func close() {
        guard let s = session else { return }
        session = nil
        ServerHub.shared.remove(s)
        server?.removeClient(central.identifier)
    }
}
