import Foundation
import CryptoKit
import LocalAuthentication
import Security

/// A Secure Enclave key per Mac. Using it requires Face ID; the Mac only knows the public half.
enum FaceUnlock {
    enum Failure: LocalizedError {
        case unavailable
        case noKey
        case accessControl

        var errorDescription: String? {
            switch self {
            case .unavailable: return String(localized: "This iPhone doesn't support Face ID unlock.")
            case .noKey: return String(localized: "Turn on Face ID unlock in the Mac tab first.")
            case .accessControl: return String(localized: "Face ID isn't set up on this iPhone.")
            }
        }
    }

    static var isAvailable: Bool { SecureEnclave.isAvailable }

    private static func account(_ macID: String) -> String { "faceunlock-\(macID)" }

    static func hasKey(for macID: String) -> Bool {
        Keychain.get(account(macID)) != nil
    }

    /// Creates a new key and returns its public key (x9.63) for the Mac.
    static func createKey(for macID: String) throws -> Data {
        guard isAvailable else { throw Failure.unavailable }
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            nil,
            kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            [.privateKeyUsage, .biometryCurrentSet],
            &error
        ) else {
            throw Failure.accessControl
        }
        let key = try SecureEnclave.P256.Signing.PrivateKey(accessControl: access)
        Keychain.set(key.dataRepresentation, for: account(macID))
        return key.publicKey.x963Representation
    }

    static func removeKey(for macID: String) {
        Keychain.delete(account(macID))
    }

    /// Asks for Face ID and signs the Mac's challenge. Calls back on the main queue.
    static func sign(nonce: Data, macID: String, reason: String, completion: @escaping (Result<Data, Error>) -> Void) {
        guard let stored = Keychain.get(account(macID)) else {
            completion(.failure(Failure.noKey))
            return
        }
        let context = LAContext()
        context.localizedReason = reason
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let key = try SecureEnclave.P256.Signing.PrivateKey(dataRepresentation: stored, authenticationContext: context)
                let signature = try key.signature(for: UnlockMessage.payload(nonce: nonce))
                DispatchQueue.main.async { completion(.success(signature.derRepresentation)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }
}
