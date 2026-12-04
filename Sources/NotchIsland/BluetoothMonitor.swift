import Foundation
import IOBluetooth

/// Memantau perangkat Bluetooth audio (AirPods, headphone) yang terhubung / terputus.
final class BluetoothMonitor: NSObject {
    var onConnect: ((String, String) -> Void)?      // (nama, alamat)
    var onDisconnect: ((String, String) -> Void)?

    private var connectNote: IOBluetoothUserNotification?
    private var disconnectNotes: [String: IOBluetoothUserNotification] = [:]
    private var startTime = Date()

    func start() {
        startTime = Date()
        connectNote = IOBluetoothDevice.register(forConnectNotifications: self,
                                                 selector: #selector(connected(_:fromDevice:)))
        let paired = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        for d in paired where d.isConnected() { watchDisconnect(d) }
    }

    private func isAudio(_ d: IOBluetoothDevice) -> Bool { d.deviceClassMajor == 0x04 }

    private func watchDisconnect(_ d: IOBluetoothDevice) {
        let key = d.addressString ?? ""
        guard disconnectNotes[key] == nil else { return }
        disconnectNotes[key] = d.register(forDisconnectNotification: self,
                                          selector: #selector(disconnected(_:fromDevice:)))
    }

    @objc private func connected(_ note: IOBluetoothUserNotification, fromDevice d: IOBluetoothDevice) {
        watchDisconnect(d)
        // abaikan notifikasi yang muncul tepat saat app baru dibuka
        guard Date().timeIntervalSince(startTime) > 3, isAudio(d) else { return }
        onConnect?(d.name ?? "Bluetooth", d.addressString ?? "")
    }

    @objc private func disconnected(_ note: IOBluetoothUserNotification, fromDevice d: IOBluetoothDevice) {
        let key = d.addressString ?? ""
        disconnectNotes[key]?.unregister()
        disconnectNotes[key] = nil
        guard isAudio(d) else { return }
        onDisconnect?(d.name ?? "Bluetooth", key)
    }
}

struct BatteryLevels {
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    var main: Int?
}

/// Membaca baterai AirPods lewat `system_profiler` (API publik tidak menyediakannya).
enum BluetoothBattery {
    static func fetch(address: String) -> BatteryLevels? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]] else { return nil }

        func norm(_ s: String) -> String { s.uppercased().filter { $0.isHexDigit } }
        let target = norm(address)

        for section in sections {
            for key in ["device_connected", "devices_list"] {
                for entry in (section[key] as? [[String: Any]] ?? []) {
                    for (_, value) in entry {
                        guard let d = value as? [String: Any],
                              let addr = d["device_address"] as? String,
                              norm(addr) == target else { continue }
                        func pct(_ k: String) -> Int? {
                            guard let s = d[k] as? String else { return nil }
                            return Int(s.filter { $0.isNumber })
                        }
                        return BatteryLevels(left: pct("device_batteryLevelLeft"),
                                             right: pct("device_batteryLevelRight"),
                                             caseLevel: pct("device_batteryLevelCase"),
                                             main: pct("device_batteryLevelMain"))
                    }
                }
            }
        }
        return nil
    }
}
