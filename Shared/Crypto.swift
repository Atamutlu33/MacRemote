import Foundation
import CryptoKit

/// Small wrapper around CryptoKit used for pairing, authentication and the encrypted session.
enum Crypto {
    static func randomData(_ count: Int = 32) -> Data {
        var generator = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
    }

    static func key(fromPIN pin: String) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data("MacRemote-PIN:\(pin)".utf8)))
    }

    static func key(fromToken token: Data) -> SymmetricKey {
        SymmetricKey(data: token)
    }

    static func proof(key: SymmetricKey, serverNonce: Data, clientNonce: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: serverNonce + clientNonce, using: key))
    }

    static func isValidProof(_ proof: Data, key: SymmetricKey, serverNonce: Data, clientNonce: Data) -> Bool {
        HMAC<SHA256>.isValidAuthenticationCode(proof, authenticating: serverNonce + clientNonce, using: key)
    }

    static func derive(_ key: SymmetricKey, serverNonce: Data, clientNonce: Data, purpose: String) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: key,
            salt: serverNonce + clientNonce,
            info: Data(purpose.utf8),
            outputByteCount: 32
        )
    }

    static func seal(_ data: Data, key: SymmetricKey) throws -> Data {
        guard let combined = try AES.GCM.seal(data, using: key).combined else { throw WireError.sealFailed }
        return combined
    }

    static func open(_ data: Data, key: SymmetricKey) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key)
    }
}
