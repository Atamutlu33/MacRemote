import Foundation

/// Constants shared by the iPhone app and the Mac helper.
enum RemoteProtocol {
    static let version = 2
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
    // Media & system
    case playPause
    case nextTrack
    case previousTrack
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

    // Trackpad
    case mouseMove(dx: Double, dy: Double)
    case mouseButton(MouseButton, isDown: Bool)
    case click(MouseButton, count: Int)
    case scroll(dx: Double, dy: Double)
    case gesture(TrackpadGesture)

    // Keyboard
    case typeText(String)
    case keyStroke(KeyStroke)

    // Face ID unlock
    case registerUnlockKey(Data)
    case requestUnlockChallenge
    case unlock(signature: Data)

    /// Input commands are frequent and don't change what the status panel shows.
    var changesState: Bool {
        switch self {
        case .mouseMove, .mouseButton, .click, .scroll, .gesture, .typeText, .keyStroke,
             .requestUnlockChallenge, .unlock, .playPause, .nextTrack, .previousTrack:
            return false
        default:
            return true
        }
    }
}

enum MouseButton: String, Codable {
    case left
    case right
}

enum TrackpadGesture: String, Codable {
    case missionControl
    case appExpose
    case spaceLeft
    case spaceRight
    case showDesktop
    case launchpad
    case back
    case forward
    case zoomIn
    case zoomOut
    case lookUp
}

enum KeyModifier: String, Codable, CaseIterable {
    case command
    case option
    case control
    case shift
}

enum SpecialKey: String, Codable {
    case returnKey
    case tab
    case space
    case delete
    case forwardDelete
    case escape
    case left
    case right
    case up
    case down
    case home
    case end
    case pageUp
    case pageDown
}

struct KeyStroke: Codable, Equatable {
    /// A single character ("c", "1", "[") or nil when `special` is used.
    var character: String?
    var special: SpecialKey?
    var modifiers: [KeyModifier]

    static func char(_ c: String, _ modifiers: [KeyModifier] = []) -> KeyStroke {
        KeyStroke(character: c, special: nil, modifiers: modifiers)
    }

    static func key(_ k: SpecialKey, _ modifiers: [KeyModifier] = []) -> KeyStroke {
        KeyStroke(character: nil, special: k, modifiers: modifiers)
    }
}

enum UnlockResult: String, Codable {
    case unlocked
    case notLocked
    case noPassword
    case badSignature
    case expired
    case failed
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
    var isLocked: Bool
    /// The Mac has the login password saved for Face ID unlock.
    var unlockPasswordSaved: Bool
    /// This iPhone's Face ID key is registered on the Mac.
    var unlockKeyRegistered: Bool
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
    case unlockKeyRegistered
}

enum ClientMessage: Codable {
    case command(Command)
}

enum ServerMessage: Codable {
    case state(MacState)
    case notice(Notice)
    case unlockChallenge(Data)
    case unlockResult(UnlockResult)
    /// What the Mac saw during a failed unlock (shown on the iPhone).
    case unlockReport(String)
}

enum UnlockMessage {
    /// Bytes the iPhone signs with its Face ID protected key.
    static func payload(nonce: Data) -> Data {
        Data("MacRemote-unlock-v1".utf8) + nonce
    }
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
