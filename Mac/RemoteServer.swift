import Foundation
import Network
import Combine
import CryptoKit

/// Listens for iPhones (Bonjour on the local network, plain TCP port for Tailscale),
/// handles pairing and forwards commands to SystemControl.
final class RemoteServer: ObservableObject {
    @Published private(set) var pin: String = RemoteServer.makePIN()
    @Published private(set) var devices: [PairingStore.Device] = []
    @Published private(set) var connectedClientIDs: Set<String> = []
    @Published private(set) var isListening = false
    @Published private(set) var lastError: String?
    @Published private(set) var addresses: [String] = []

    let store = PairingStore()
    let system = SystemControl()
    let macName: String

    private let sampler = StatusSampler()
    private var listener: NWListener?
    private var sessions: [ClientSession] = []
    private var failedPINAttempts = 0
    private var stateTimer: Timer?
    private var restartWork: DispatchWorkItem?

    enum PairingCheck {
        case ok(pinKey: SymmetricKey)
        case wrong
        case tooManyAttempts
    }

    init() {
        macName = Host.current().localizedName ?? "Mac"
        devices = store.devices
        addresses = NetworkInfo.addresses()
        _ = sampler.cpuUsage() // prime the CPU delta
    }

    static func makePIN() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }

    // MARK: - Listener

    func start() {
        guard listener == nil else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            guard let port = NWEndpoint.Port(rawValue: RemoteProtocol.defaultPort) else { return }
            let listener = try NWListener(using: parameters, on: port)

            var txt = NWTXTRecord()
            txt["id"] = store.serverID
            listener.service = NWListener.Service(name: macName, type: RemoteProtocol.serviceType, domain: nil, txtRecord: txt)

            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isListening = true
                    self.lastError = nil
                case .failed(let error):
                    self.isListening = false
                    self.lastError = error.localizedDescription
                    self.scheduleRestart()
                case .cancelled:
                    self.isListening = false
                default:
                    break
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            lastError = error.localizedDescription
            scheduleRestart()
        }

        if stateTimer == nil {
            stateTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                self?.broadcastState()
            }
        }
    }

    private func scheduleRestart() {
        listener?.cancel()
        listener = nil
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.start() }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: work)
    }

    private func accept(_ connection: NWConnection) {
        let session = ClientSession(link: FramedConnection(connection), server: self)
        sessions.append(session)
        session.start()
    }

    // MARK: - Session callbacks

    func sessionClosed(_ session: ClientSession) {
        sessions.removeAll { $0 === session }
        updateConnected()
    }

    func sessionAuthenticated(_ session: ClientSession) {
        devices = store.devices
        updateConnected()
        session.send(.state(currentState()))
    }

    func verifyPairing(proof: Data, serverNonce: Data, clientNonce: Data) -> PairingCheck {
        let key = Crypto.key(fromPIN: pin)
        if Crypto.isValidProof(proof, key: key, serverNonce: serverNonce, clientNonce: clientNonce) {
            failedPINAttempts = 0
            pin = Self.makePIN() // a PIN is good for one pairing only
            return .ok(pinKey: key)
        }
        failedPINAttempts += 1
        if failedPINAttempts >= 5 {
            failedPINAttempts = 0
            pin = Self.makePIN()
            return .tooManyAttempts
        }
        return .wrong
    }

    func handle(_ command: Command, from session: ClientSession) {
        if let notice = system.perform(command) {
            session.send(.notice(notice))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.broadcastState()
        }
    }

    // MARK: - Menu actions

    func regeneratePIN() {
        failedPINAttempts = 0
        pin = Self.makePIN()
    }

    func unpair(_ clientID: String) {
        store.remove(clientID: clientID)
        devices = store.devices
        for session in sessions where session.clientID == clientID {
            session.close()
        }
    }

    func refreshAddresses() {
        addresses = NetworkInfo.addresses()
    }

    // MARK: - State

    private func updateConnected() {
        connectedClientIDs = Set(sessions.filter(\.isAuthenticated).compactMap(\.clientID))
    }

    private func broadcastState() {
        let active = sessions.filter(\.isAuthenticated)
        guard !active.isEmpty else { return }
        let state = currentState()
        for session in active {
            session.send(.state(state))
        }
    }

    func currentState() -> MacState {
        let audio = system.audioState()
        let memory = sampler.memory()
        return MacState(
            name: macName,
            volume: audio.volume,
            muted: audio.muted,
            brightness: system.brightness(),
            battery: sampler.battery(),
            cpu: sampler.cpuUsage(),
            memoryUsed: memory.used,
            memoryTotal: memory.total,
            uptime: ProcessInfo.processInfo.systemUptime,
            accessibilityGranted: system.isAccessibilityGranted
        )
    }
}

