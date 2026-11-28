import Foundation
import CoreBluetooth

/// Shared constants. Keep these in sync with the Android app (Protocol.kt).
enum SyncoProtocol {
    static let version = 1
    static let tcpPort: UInt16 = 47390
    static let bonjourType = "_synco._tcp"

    static let bleService = CBUUID(string: "2B3E2D41-2E29-4FA6-9B31-59648166BDFE")
    /// Phone -> Mac (write / write without response)
    static let bleRx = CBUUID(string: "66B2FD2F-AAAA-430F-8598-598ACD49F3BE")
    /// Mac -> Phone (notify)
    static let bleTx = CBUUID(string: "14415C49-D0BA-4D53-93AA-D307E6836323")
}

/// Splits an incoming byte stream into newline-delimited UTF-8 lines.
struct LineBuffer {
    private var data = Data()

    mutating func append(_ chunk: Data) -> [String] {
        data.append(chunk)
        var lines: [String] = []
        while let idx = data.firstIndex(of: 0x0A) {
            let lineData = data[data.startIndex..<idx]
            data.removeSubrange(data.startIndex...idx)
            if let s = String(data: lineData, encoding: .utf8), !s.isEmpty {
                lines.append(s)
            }
        }
        // Protect against a misbehaving client that never sends a newline.
        if data.count > 1_000_000 { data.removeAll() }
        return lines
    }
}

enum JSON {
    static func encode(_ dict: [String: Any]) -> String? {
        guard let d = try? JSONSerialization.data(withJSONObject: dict, options: []) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func decode(_ line: String) -> [String: Any]? {
        guard let d = line.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
    }
}
