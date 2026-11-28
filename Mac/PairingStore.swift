import Foundation

/// Remembers which iPhones are allowed to connect.
final class PairingStore {
    struct Device: Codable, Identifiable, Equatable {
        var id: String
        var name: String
        var token: Data
        var pairedAt: Date
    }

    let serverID: String
    private(set) var devices: [Device]

    private let defaults = UserDefaults.standard
    private static let serverIDKey = "serverID"
    private static let devicesKey = "pairedDevices"

    init() {
        let store = UserDefaults.standard
        if let id = store.string(forKey: Self.serverIDKey) {
            serverID = id
        } else {
            let id = UUID().uuidString
            store.set(id, forKey: Self.serverIDKey)
            serverID = id
        }
        if let data = store.data(forKey: Self.devicesKey),
           let list = try? JSONDecoder().decode([Device].self, from: data) {
            devices = list
        } else {
            devices = []
        }
    }

    func token(for clientID: String) -> Data? {
        devices.first { $0.id == clientID }?.token
    }

    /// Returns the token for this device, creating one on first pairing.
    func pair(clientID: String, name: String) -> Data {
        if let index = devices.firstIndex(where: { $0.id == clientID }) {
            devices[index].name = name
            save()
            return devices[index].token
        }
        let token = Crypto.randomData(32)
        devices.append(Device(id: clientID, name: name, token: token, pairedAt: Date()))
        save()
        return token
    }

    func remove(clientID: String) {
        devices.removeAll { $0.id == clientID }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(devices) {
            defaults.set(data, forKey: Self.devicesKey)
        }
    }
}
