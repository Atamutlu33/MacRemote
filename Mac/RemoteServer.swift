import CoreGraphics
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

    @Published private(set) var unlockPasswordSaved = false
    @Published private(set) var lastUnlockAttempt: String?

    let store = PairingStore()
    let system = SystemControl()
    let input = InputControl()
    let unlocker = UnlockService()
    let nowPlaying = NowPlayingService()
    let screen = ScreenStreamer()
    let macName: String

    private let sampler = StatusSampler()
    private var listener: NWListener?
    private var sessions: [ClientSession] = []
    private var failedPINAttempts = 0
    private var stateTimer: Timer?
    private var restartWork: DispatchWorkItem?
    private var lastAccessibilityNotice = Date.distantPast

    enum PairingCheck {
        case ok(pinKey: SymmetricKey)
        case wrong
        case tooManyAttempts
    }

    init() {
        macName = Host.current().localizedName ?? "Mac"
        devices = store.devices
        addresses = NetworkInfo.addresses()
        unlockPasswordSaved = unlocker.isPasswordSaved
        _ = sampler.cpuUsage() // prime the CPU delta

        unlocker.onLockChange = { [weak self] _ in
            guard let self else { return }
            self.lastUnlockAttempt = self.unlocker.lastAttempt
            // Tell the iPhone right away so the Unlock button appears/disappears.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.broadcastState() }
        }
        unlocker.startObservingLock()

        screen.onFrame = { [weak self] frame in
            guard let self else { return }
            var needsKeyframe = false
            for session in self.sessions where session.wantsScreen {
                if !session.sendVideo(frame) { needsKeyframe = true }
            }
            if needsKeyframe { self.requestKeyframeThrottled() }
            self.updateFlowControl()
        }
        screen.onStatus = { [weak self] status in
            guard let self else { return }
            for session in self.sessions where session.wantsScreen {
                session.send(.screenStatus(status))
            }
        }
    }

    static func makePIN() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }

    // MARK: - Listener

    func start() {
        guard listener == nil else { return }
        do {
            let tcp = NWProtocolTCP.Options()
            tcp.noDelay = true  // small messages (pointer, clicks) go out at once
            let parameters = NWParameters(tls: nil, tcp: tcp)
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
                guard let self else { return }
                self.broadcastState()
                self.refreshNowPlaying()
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
        updateScreenStream()
        updateFlowControl()
    }

    func sessionAuthenticated(_ session: ClientSession) {
        devices = store.devices
        updateConnected()
        session.send(.state(state(for: session, base: currentState())))
        refreshNowPlaying()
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
        switch command {
        case .mouseMove(let dx, let dy):
            guard requireAccessibility(session) else { return }
            input.move(dx: dx, dy: dy)
        case .mouseButton(let button, let isDown):
            guard requireAccessibility(session) else { return }
            input.button(button, isDown: isDown)
        case .click(let button, let count):
            guard requireAccessibility(session) else { return }
            input.click(button, count: count)
        case .scroll(let dx, let dy):
            guard requireAccessibility(session) else { return }
            input.scroll(dx: dx, dy: dy)
        case .gesture(let gesture):
            guard requireAccessibility(session) else { return }
            input.perform(gesture)
        case .typeText(let text):
            guard requireAccessibility(session) else { return }
            input.type(text)
        case .keyStroke(let stroke):
            guard requireAccessibility(session) else { return }
            input.keyStroke(stroke)

        case .moveTo(let x, let y):
            guard requireAccessibility(session) else { return }
            input.moveTo(screenPoint(x: x, y: y))
        case .clickAt(let x, let y, let button, let count):
            guard requireAccessibility(session) else { return }
            input.click(button, count: count, at: screenPoint(x: x, y: y))
        case .startScreen(let quality):
            session.wantsScreen = true
            session.resetVideo()
            screenQuality = quality
            lastCursor = CGPoint(x: -1, y: -1)
            updateScreenStream()
            updateFlowControl()
            screen.requestKeyframe()
        case .stopScreen:
            session.wantsScreen = false
            updateScreenStream()
        case .requestKeyframe:
            session.resetVideo()
            updateFlowControl()
            requestKeyframeThrottled(force: true)
        case .frameAck(let seq):
            session.ackFrame(seq)
            updateFlowControl()

        case .registerUnlockKey(let key):
            guard let clientID = session.clientID,
                  (try? P256.Signing.PublicKey(x963Representation: key)) != nil else { return }
            store.setUnlockKey(key, for: clientID)
            devices = store.devices
            session.send(.notice(.unlockKeyRegistered))
            broadcastState()
        case .requestUnlockChallenge:
            session.send(.unlockChallenge(session.makeUnlockNonce()))
        case .unlock(let signature):
            guard let clientID = session.clientID, let key = store.unlockKey(for: clientID) else {
                session.send(.unlockResult(.badSignature))
                return
            }
            guard let nonce = session.takeUnlockNonce() else {
                session.send(.unlockResult(.expired))
                return
            }
            guard UnlockService.isValid(signature: signature, nonce: nonce, publicKey: key) else {
                session.send(.unlockResult(.badSignature))
                return
            }
            unlocker.unlock(input: input) { [weak self, weak session] result in
                session?.send(.unlockResult(result))
                if result != .unlocked, let report = self?.unlocker.lastAttempt {
                    session?.send(.unlockReport(report))
                }
                self?.broadcastState()
            }

        case .playPause, .nextTrack, .previousTrack:
            if let notice = system.perform(command) {
                session.send(.notice(notice))
            }
            // Show the new song / state quickly (Live Activity buttons wait for this).
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.refreshNowPlaying()
            }

        default:
            if let notice = system.perform(command) {
                session.send(.notice(notice))
            }
        }

        if command.changesState {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                self?.broadcastState()
            }
        }
    }

    /// Mouse and keyboard need Accessibility. Tells the iPhone (at most every few seconds) when it's missing.
    private func requireAccessibility(_ session: ClientSession) -> Bool {
        if system.isAccessibilityGranted { return true }
        if Date().timeIntervalSince(lastAccessibilityNotice) > 4 {
            lastAccessibilityNotice = Date()
            session.send(.notice(.accessibilityNeeded))
        }
        return false
    }

    // MARK: - Screen & now playing

    private func screenPoint(x: Double, y: Double) -> CGPoint {
        let bounds = screen.displayBounds
        return CGPoint(x: bounds.minX + min(max(x, 0), 1) * bounds.width,
                       y: bounds.minY + min(max(y, 0), 1) * bounds.height)
    }

    private var screenQuality: ScreenQuality = .auto
    private var screenPaused = false
    private var lastKeyframeRequest = Date.distantPast
    private var cursorTimer: Timer?
    private var lastCursor = CGPoint(x: -1, y: -1)

    private func updateScreenStream() {
        if sessions.contains(where: { $0.isAuthenticated && $0.wantsScreen }) {
            screen.start(quality: screenQuality)
            startCursorUpdates()
        } else {
            screen.stop()
            screenPaused = false
            screen.setPaused(false)
            cursorTimer?.invalidate()
            cursorTimer = nil
        }
    }

    /// Pauses encoding while an iPhone is more than a few frames behind, so the delay never builds up.
    private func updateFlowControl() {
        let behind = sessions.map(\.framesInFlight).max() ?? 0
        if behind >= ClientSession.frameWindow {
            if !screenPaused {
                screenPaused = true
                screen.setPaused(true)
                screen.reportCongestion()
            }
        } else if screenPaused, behind <= ClientSession.frameWindow / 2 {
            screenPaused = false
            screen.setPaused(false)
        }
    }

    private func requestKeyframeThrottled(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastKeyframeRequest) > 0.5 else { return }
        lastKeyframeRequest = Date()
        screen.requestKeyframe()
    }

    /// Sends the pointer position ~120 times a second while it moves; the iPhone draws it itself.
    private func startCursorUpdates() {
        guard cursorTimer == nil else { return }
        lastCursor = CGPoint(x: -1, y: -1)
        let timer = Timer(timeInterval: 1.0 / 120.0, repeats: true) { [weak self] _ in
            self?.sendCursor()
        }
        RunLoop.main.add(timer, forMode: .common)
        cursorTimer = timer
    }

    private func sendCursor() {
        guard let location = CGEvent(source: nil)?.location else { return }
        guard abs(location.x - lastCursor.x) >= 0.5 || abs(location.y - lastCursor.y) >= 0.5 else { return }
        lastCursor = location
        let bounds = screen.displayBounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        let message = ServerMessage.cursor(x: Double((location.x - bounds.minX) / bounds.width),
                                           y: Double((location.y - bounds.minY) / bounds.height))
        for session in sessions where session.isAuthenticated && session.wantsScreen {
            session.send(message)
        }
    }

    private func refreshNowPlaying() {
        guard sessions.contains(where: \.isAuthenticated) else { return }
        nowPlaying.refresh { [weak self] changed in
            if changed { self?.broadcastState() }
        }
    }

    // MARK: - Face ID unlock settings

    func saveUnlockPassword(_ password: String) throws {
        try unlocker.savePassword(password)
        unlockPasswordSaved = unlocker.isPasswordSaved
        broadcastState()
    }

    func deleteUnlockPassword() {
        unlocker.deletePassword()
        unlockPasswordSaved = unlocker.isPasswordSaved
        broadcastState()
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
        let base = currentState()
        for session in active {
            session.send(.state(state(for: session, base: base)))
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
            accessibilityGranted: system.isAccessibilityGranted,
            isLocked: unlocker.isScreenLocked,
            unlockPasswordSaved: unlocker.isPasswordSaved,
            unlockKeyRegistered: false,
            nowPlaying: nowPlaying.current
        )
    }

    private func state(for session: ClientSession, base: MacState) -> MacState {
        var state = base
        if let clientID = session.clientID {
            state.unlockKeyRegistered = store.unlockKey(for: clientID) != nil
        }
        return state
    }
}

