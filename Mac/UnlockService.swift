import Foundation
import AppKit
import CryptoKit
import IOKit.pwr_mgt
import OpenDirectory
import Security

/// Keeps the login password in the Mac's Keychain and types it into the lock screen
/// after the iPhone proves Face ID with its Secure Enclave key.
final class UnlockService {
    private let service = "com.atamutlu.MacRemoteHelper.unlock"
    private let account = NSUserName()
    private(set) var isPasswordSaved: Bool = false

    init() {
        isPasswordSaved = passwordItemExists()
    }

    // MARK: - Password

    enum PasswordError: LocalizedError {
        case wrongPassword
        case keychain(OSStatus)

        var errorDescription: String? {
            switch self {
            case .wrongPassword:
                return String(localized: "That isn't your Mac login password.")
            case .keychain(let status):
                return String(localized: "Keychain error \(Int(status)).")
            }
        }
    }

    func savePassword(_ password: String) throws {
        guard Self.verify(password: password) else { throw PasswordError.wrongPassword }
        deletePassword()
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrLabel as String: "MacRemote Face ID unlock",
            kSecValueData as String: Data(password.utf8),
        ]
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw PasswordError.keychain(status) }
        isPasswordSaved = true
    }

    func deletePassword() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        isPasswordSaved = false
    }

    private func passwordItemExists() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess
    }

    private func readPassword() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Checks the password against the local user account.
    static func verify(password: String) -> Bool {
        do {
            let session = ODSession.default()
            let node = try ODNode(session: session, type: ODNodeType(kODNodeTypeLocalNodes))
            let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try record.verifyPassword(password)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Lock state

    var isScreenLocked: Bool {
        guard let info = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        if let locked = info["CGSSessionScreenIsLocked"] as? Bool { return locked }
        if let locked = info["CGSSessionScreenIsLocked"] as? Int { return locked != 0 }
        return false
    }

    // MARK: - Signature

    static func isValid(signature: Data, nonce: Data, publicKey: Data) -> Bool {
        guard let key = try? P256.Signing.PublicKey(x963Representation: publicKey),
              let parsed = try? P256.Signing.ECDSASignature(derRepresentation: signature) else { return false }
        return key.isValidSignature(parsed, for: UnlockMessage.payload(nonce: nonce))
    }

    // MARK: - Unlock

    func unlock(input: InputControl, completion: @escaping (UnlockResult) -> Void) {
        guard isScreenLocked else {
            completion(.notLocked)
            return
        }
        guard let password = readPassword() else {
            completion(.noPassword)
            return
        }

        wakeDisplay()
        // Nudge the lock screen so the password field is ready.
        input.move(dx: 1, dy: 0)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            input.type(password)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                input.press(keyCode: KeyCodes.returnKey, flags: [])
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
                    completion(self?.isScreenLocked == false ? .unlocked : .failed)
                }
            }
        }
    }

    private func wakeDisplay() {
        var assertion: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("MacRemote unlock" as CFString, kIOPMUserActiveLocal, &assertion)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            IOPMAssertionRelease(assertion)
        }
    }
}
