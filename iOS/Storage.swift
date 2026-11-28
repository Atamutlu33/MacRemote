import Foundation
import Security

/// A Mac this iPhone has paired with.
struct SavedMac: Codable, Identifiable, Equatable {
    var id: String // the Mac's serverID
    var name: String
    /// Address typed by the user (Tailscale name or IP). Wins over the automatic one.
    var manualHost: String?
    /// Tailscale address the Mac reported on its last connection.
    var tailscaleHost: String?
    var port: UInt16 = RemoteProtocol.defaultPort

    var remoteHost: String? {
        if let manualHost, !manualHost.isEmpty { return manualHost }
        return tailscaleHost
    }
}

enum MacStore {
    private static let macsKey = "savedMacs"
    private static let lastKey = "lastMacID"

    static func load() -> [SavedMac] {
        guard let data = UserDefaults.standard.data(forKey: macsKey),
              let macs = try? JSONDecoder().decode([SavedMac].self, from: data) else { return [] }
        return macs
    }

    static func save(_ macs: [SavedMac]) {
        if let data = try? JSONEncoder().encode(macs) {
            UserDefaults.standard.set(data, forKey: macsKey)
        }
    }

    static var lastMacID: String? {
        get { UserDefaults.standard.string(forKey: lastKey) }
        set { UserDefaults.standard.set(newValue, forKey: lastKey) }
    }
}

enum Keychain {
    private static let service = "MacRemote"

    private static func query(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    static func set(_ data: Data, for account: String) {
        SecItemDelete(query(account) as CFDictionary)
        var item = query(account)
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ account: String) -> Data? {
        var item = query(account)
        item[kSecReturnData as String] = true
        item[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(item as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    static func delete(_ account: String) {
        SecItemDelete(query(account) as CFDictionary)
    }

    static func tokenAccount(_ serverID: String) -> String { "token-\(serverID)" }
}

enum ClientIdentity {
    /// Stable ID for this iPhone, kept in the Keychain so it survives reinstalls.
    static let id: String = {
        if let data = Keychain.get("client-id"), let value = String(data: data, encoding: .utf8) {
            return value
        }
        let value = UUID().uuidString
        Keychain.set(Data(value.utf8), for: "client-id")
        return value
    }()
}
