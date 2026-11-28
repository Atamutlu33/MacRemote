import Foundation

/// Constants shared by the iPhone app and the Mac helper.
enum RemoteProtocol {
    static let version = 1
    static let serviceType = "_macremote._tcp"
    static let defaultPort: UInt16 = 52525
    static let maxFrameSize = 1_048_576
}

// MARK: - Handshake (sent unencrypted, authenticated with HMAC)

/// First message the Mac sends after a connection opens.
struct Hello: Codable {
    var version: Int
    var serverID: String
    var name: String
    var nonce: Data
    var addresses: [String]
}

enum AuthMode: String, Codable {
    /// First-time pairing, proven with the PIN shown on the Mac.
    case pair
    /// Returning device, proven with the token it received when pairing.
    case auth
}

struct AuthRequest: Codable {
    var mode: AuthMode
    var clientID: String
    var clientName: String
    var nonce: Data
    var proof: Data
}

enum AuthFailure: String, Codable {
    case wrongPIN
    case tooManyAttempts
    case unknownDevice
    case badRequest
}

struct AuthResponse: Codable {
    var ok: Bool
    var failure: AuthFailure?
    /// Only present after pairing: the long-term token, sealed with a key derived from the PIN.
    var sealedToken: Data?
}

// MARK: - Session messages (AES-GCM encrypted)

enum Command: Codable, Equatable {
    case playPause
    case setVolume(Int)
    case changeVolume(Int)
    case toggleMute
    case setBrightness(Double)
    case changeBrightness(Double)
    case sleep
    case displayOff
    case lock
    case restart
    case shutDown
    case refresh
}

struct BatteryInfo: Codable, Equatable {
    var percent: Int
    var isCharging: Bool
    var onAC: Bool
    var minutesRemaining: Int?
}

struct MacState: Codable, Equatable {
    var name: String
    /// 0...100, nil when the current output device has no volume control.
    var volume: Int?
    var muted: Bool
    /// 0...1, nil when there is no controllable built-in display.
    var brightness: Double?
    var battery: BatteryInfo?
    /// 0...1
    var cpu: Double
    var memoryUsed: UInt64
    var memoryTotal: UInt64
    var uptime: TimeInterval
    var accessibilityGranted: Bool
}

enum Notice: String, Codable {
    case goingToSleep
    case displayOff
    case lockingScreen
    case restarting
    case shuttingDown
    case accessibilityNeeded
    case brightnessUnavailable
    case actionFailed
}

enum ClientMessage: Codable {
    case command(Command)
}

enum ServerMessage: Codable {
    case state(MacState)
    case notice(Notice)
}

// MARK: - JSON

enum Wire {
    static func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try JSONDecoder().decode(type, from: data)
    }
}

enum WireError: Error {
    case frameTooLarge
    case sealFailed
}

/// Tailscale hands out addresses from 100.64.0.0/10.
func isTailscaleAddress(_ address: String) -> Bool {
    let parts = address.split(separator: ".").compactMap { Int($0) }
    guard parts.count == 4 else { return false }
    return parts[0] == 100 && (64...127).contains(parts[1])
}
