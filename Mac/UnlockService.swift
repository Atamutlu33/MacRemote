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

    /// Lock state reported by the system's distributed notifications (nil until the first one).
    private var notifiedLocked: Bool?
    private var observers: [NSObjectProtocol] = []

    /// Called on the main queue whenever the screen locks or unlocks.
    var onLockChange: ((Bool) -> Void)?

    /// Short description of the last unlock attempt, shown in the Mac window.
    private(set) var lastAttempt: String?

    func startObservingLock() {
        let center = DistributedNotificationCenter.default()
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in
            self?.notifiedLocked = true
            self?.onLockChange?(true)
        })
        observers.append(center.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            self?.notifiedLocked = false
            self?.onLockChange?(false)
        })
    }

    var isScreenLocked: Bool {
        if let info = CGSessionCopyCurrentDictionary() as? [String: Any] {
            if let locked = info["CGSSessionScreenIsLocked"] as? Bool, locked { return true }
            if let locked = info["CGSSessionScreenIsLocked"] as? Int, locked != 0 { return true }
        }
        if notifiedLocked == true { return true }
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.loginwindow" { return true }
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
            record(String(localized: "Mac wasn't locked – nothing typed"))
            completion(.notLocked)
            return
        }
        guard let password = readPassword() else {
            record(String(localized: "No saved password (or Keychain refused access)"))
            completion(.noPassword)
            return
        }

        record(String(localized: "Waking the display…"))
        wakeDisplay()
        input.move(dx: 2, dy: 0)
        input.move(dx: -2, dy: 0)

        let layout = KeyboardLayoutMap.current()
        let missing = password.filter { layout[$0] == nil }.count

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.2) { [weak self] in
            // Clear anything already in the field, then type key by key.
            input.releaseAllModifiers()
            usleep(30_000)
            for _ in 0..<4 {
                input.press(keyCode: KeyCodes.delete, flags: [])
                usleep(15_000)
            }
            for character in password {
                if let key = layout[character] {
                    input.press(keyCode: key.code, flags: key.flags)
                } else {
                    input.type(String(character))
                }
                usleep(35_000)
            }
            usleep(120_000)
            input.press(keyCode: KeyCodes.returnKey, flags: [])

            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                guard let self else { return }
                if self.isScreenLocked {
                    self.record(missing > 0
                        ? String(localized: "Typed the password but the Mac stayed locked (\(missing) characters not on the current keyboard layout)")
                        : String(localized: "Typed the password but the Mac stayed locked"))
                    completion(.failed)
                } else {
                    self.record(String(localized: "Unlocked"))
                    completion(.unlocked)
                }
            }
        }
    }

    private func record(_ text: String) {
        let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
        lastAttempt = "\(time) · \(text)"
        onLockChange?(isScreenLocked)
    }

    private func wakeDisplay() {
        var assertion: IOPMAssertionID = 0
        IOPMAssertionDeclareUserActivity("MacRemote unlock" as CFString, kIOPMUserActiveLocal, &assertion)
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            IOPMAssertionRelease(assertion)
        }
    }
}
