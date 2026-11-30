import Foundation
import Network
import Combine
import CryptoKit
import LocalAuthentication

/// Finds, pairs with and talks to the Mac. All work happens on the main queue.
final class ConnectionManager: ObservableObject {
    /// One connection for the whole app, also used by Live Activity and Control Center buttons.
    static let shared = ConnectionManager()

    enum Phase: Equatable {
        case idle
        case connecting
        case needsPIN
        case pairing
        case connected
        case unreachable
    }

    enum Target: Equatable {
        case saved(String)
        case discovered(MacBrowser.Found)
        case manual(host: String, port: UInt16)
    }

    struct Banner: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let isWarning: Bool
    }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var target: Target?
    @Published private(set) var state: MacState?
    @Published private(set) var savedMacs: [SavedMac] = MacStore.load()
    @Published private(set) var macName: String?
    @Published private(set) var isRemote = false
    @Published private(set) var pinError: String?
    /// True from the moment a PIN is needed until pairing succeeds or is cancelled.
    @Published private(set) var isPairingFlow = false
    @Published var banner: Banner?
    @Published private(set) var isUnlocking = false
    private var unlockAttempt = 0
    /// Bumped when this iPhone's Face ID key changes, so views refresh.
    @Published private(set) var faceKeyVersion = 0

    let browser = MacBrowser()
    /// Frames for the Screen tab (kept apart so 15 frames a second don't redraw every view).
    let screenFeed = ScreenFeed()

    private static let deviceName = "iPhone"

    private var link: FramedConnection?
    private var hello: Hello?
    private var clientNonce = Data()
    private var pendingToken: Data?
    private var pendingPINKey: SymmetricKey?
    private var connectingManualHost: String?
    private var reconnectWork: DispatchWorkItem?
    private var retryCount = 0
    private var isActive = false
    /// Background work (Live Activity / Control Center buttons) that needs the link while the app is closed.
    private var backgroundHolds = 0
    private var canConnect: Bool { isActive || backgroundHolds > 0 }
    private var lastThrottledSend = Date.distantPast
    private var throttledWork: DispatchWorkItem?
    private var cancellables: Set<AnyCancellable> = []

    init() {
        screenFeed.sendCommand = { [weak self] command in
            guard let self, self.phase == .connected else { return }
            self.send(command)
        }
        browser.$found
            .sink { [weak self] found in
                DispatchQueue.main.async { self?.browserChanged(found) }
            }
            .store(in: &cancellables)

        if let last = MacStore.lastMacID, let mac = savedMacs.first(where: { $0.id == last }) {
            target = .saved(last)
            macName = mac.name
        }
    }

    var currentSavedMac: SavedMac? {
        guard case .saved(let id) = target else { return nil }
        return savedMacs.first { $0.id == id }
    }

    var hasFaceUnlockKey: Bool {
        _ = faceKeyVersion
        guard let id = currentSavedMac?.id else { return false }
        return FaceUnlock.hasKey(for: id)
    }

    // MARK: - Face ID unlock

    func enableFaceUnlock() {
        guard phase == .connected, let id = currentSavedMac?.id else { return }
        do {
            let publicKey = try FaceUnlock.createKey(for: id)
            faceKeyVersion += 1
            send(.registerUnlockKey(publicKey))
        } catch {
            banner = Banner(text: error.localizedDescription, isWarning: true)
        }
    }

    func unlockMac() {
        guard phase == .connected, !isUnlocking else { return }
        guard let id = currentSavedMac?.id, FaceUnlock.hasKey(for: id) else {
            banner = Banner(text: String(localized: "Turn on Face ID unlock in the Mac tab first."), isWarning: true)
            return
        }
        isUnlocking = true
        unlockAttempt += 1
        let attempt = unlockAttempt
        send(.requestUnlockChallenge)
        // Safety net in case the Mac never answers.
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { [weak self] in
            guard let self, self.isUnlocking, self.unlockAttempt == attempt else { return }
            self.isUnlocking = false
            self.banner = Banner(text: String(localized: "The Mac didn't answer the unlock request."), isWarning: true)
        }
    }

    private func answerUnlockChallenge(_ nonce: Data) {
        guard isUnlocking, let id = currentSavedMac?.id else { return }
        let reason = String(localized: "Unlock \(macName ?? "your Mac")")
        FaceUnlock.sign(nonce: nonce, macID: id, reason: reason) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let signature):
                guard self.phase == .connected else {
                    self.isUnlocking = false
                    self.banner = Banner(text: String(localized: "Lost the connection to the Mac. Try again."), isWarning: true)
                    return
                }
                self.send(.unlock(signature: signature))
            case .failure(let error):
                self.isUnlocking = false
                if let laError = error as? LAError, laError.code == .userCancel || laError.code == .appCancel {
                    return
                }
                self.banner = Banner(text: String(localized: "Face ID signing failed: \(error.localizedDescription)"), isWarning: true)
            }
        }
    }

    private func show(_ result: UnlockResult) {
        isUnlocking = false
        switch result {
        case .unlocked:
            banner = Banner(text: String(localized: "Mac unlocked"), isWarning: false)
        case .notLocked:
            banner = Banner(text: String(localized: "The Mac isn't locked."), isWarning: false)
        case .noPassword:
            banner = Banner(text: String(localized: "Save your password in MacRemoteHelper on the Mac first."), isWarning: true)
        case .badSignature, .expired:
            banner = Banner(text: String(localized: "Face ID check failed. Turn Face ID unlock off and on again in the Mac tab."), isWarning: true)
        case .failed:
            banner = Banner(text: String(localized: "The Mac didn't unlock. Is the saved password still correct?"), isWarning: true)
        }
    }

    // MARK: - Background (Live Activity & Control Center)

    /// Sends a command even when the app is closed: connects if needed, waits for the Mac's answer
    /// (so the Live Activity shows the new song), then lets the link go again.
    func runInBackground(_ command: Command) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.async {
                self.performWhenConnected(command) { continuation.resume() }
            }
        }
    }

    private func performWhenConnected(_ command: Command, done: @escaping () -> Void) {
        guard target != nil else {
            done()
            return
        }
        backgroundHolds += 1
        if link == nil {
            browser.start()
            retryCount = 0
            connectTarget(waitForBonjour: true)
        }
        waitForConnection(deadline: Date().addingTimeInterval(10)) { [weak self] connected in
            guard let self else { return done() }
            if connected { self.send(command) }
            // Give the Mac a moment to report the new state, then release the link.
            DispatchQueue.main.asyncAfter(deadline: .now() + (connected ? 1.5 : 0)) {
                self.releaseBackgroundHold()
                done()
            }
        }
    }

    private func waitForConnection(deadline: Date, completion: @escaping (Bool) -> Void) {
        if phase == .connected { return completion(true) }
        if Date() > deadline || phase == .needsPIN { return completion(false) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.waitForConnection(deadline: deadline, completion: completion) ?? completion(false)
        }
    }

    private func releaseBackgroundHold() {
        backgroundHolds = max(0, backgroundHolds - 1)
        guard backgroundHolds == 0, !isActive else { return }
        reconnectWork?.cancel()
        closeLink()
        browser.stop()
        if target != nil { phase = .unreachable }
    }

    // MARK: - Lifecycle

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active
        if active {
            browser.start()
            retryCount = 0
            if link == nil, target != nil {
                connectTarget(waitForBonjour: true)
            }
        } else {
            guard backgroundHolds == 0 else { return }
            reconnectWork?.cancel()
            closeLink()
            browser.stop()
            if target != nil {
                phase = isPairingFlow ? .connecting : .unreachable
            }
        }
    }

    // MARK: - Choosing a Mac

    func select(_ mac: SavedMac) {
        target = .saved(mac.id)
        macName = mac.name
        state = nil
        retryCount = 0
        connectTarget(waitForBonjour: false)
    }

    func select(_ found: MacBrowser.Found) {
        if let id = found.serverID, savedMacs.contains(where: { $0.id == id }) {
            target = .saved(id)
        } else {
            target = .discovered(found)
        }
        macName = found.name
        state = nil
        retryCount = 0
        connectTarget(waitForBonjour: false)
    }

    func connectManually(host: String, port: UInt16) {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        target = .manual(host: trimmed, port: port)
        macName = trimmed
        state = nil
        retryCount = 0
        connectTarget(waitForBonjour: false)
    }

    func retry() {
        retryCount = 0
        connectTarget(waitForBonjour: false)
    }

    /// Back to the Mac list.
    func disconnect() {
        reconnectWork?.cancel()
        target = nil
        closeLink()
        phase = .idle
        state = nil
        pinError = nil
        isPairingFlow = false
        macName = nil
        MacStore.lastMacID = nil
        LiveActivityController.shared.end()
    }

    func cancelPairing() {
        disconnect()
    }

    func forget(_ mac: SavedMac) {
        Keychain.delete(Keychain.tokenAccount(mac.id))
        FaceUnlock.removeKey(for: mac.id)
        savedMacs.removeAll { $0.id == mac.id }
        MacStore.save(savedMacs)
        if case .saved(let id) = target, id == mac.id {
            disconnect()
        }
    }

    func setManualHost(_ host: String) {
        guard case .saved(let id) = target, let index = savedMacs.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        savedMacs[index].manualHost = trimmed.isEmpty ? nil : trimmed
        MacStore.save(savedMacs)
    }

    // MARK: - Pairing

    func submitPIN(_ pin: String) {
        guard let hello, let link, phase == .needsPIN else { return }
        let key = Crypto.key(fromPIN: pin)
        clientNonce = Crypto.randomData()
        pendingPINKey = key
        pendingToken = nil
        pinError = nil
        phase = .pairing
        let request = AuthRequest(
            mode: .pair,
            clientID: ClientIdentity.id,
            clientName: Self.deviceName,
            nonce: clientNonce,
            proof: Crypto.proof(key: key, serverNonce: hello.nonce, clientNonce: clientNonce)
        )
        link.send(request, encrypted: false)
    }

    // MARK: - Commands

    func send(_ command: Command) {
        guard phase == .connected, let link else { return }
        link.send(ClientMessage.command(command))
        applyOptimistic(command)
    }

    /// For sliders: at most ~12 messages per second, and the last value always goes out.
    func sendThrottled(_ command: Command) {
        throttledWork?.cancel()
        let interval = 0.08
        let elapsed = Date().timeIntervalSince(lastThrottledSend)
        if elapsed >= interval {
            lastThrottledSend = Date()
            send(command)
        } else {
            let work = DispatchWorkItem { [weak self] in
                self?.lastThrottledSend = Date()
                self?.send(command)
            }
            throttledWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (interval - elapsed), execute: work)
        }
    }

    private func applyOptimistic(_ command: Command) {
        guard var updated = state else { return }
        switch command {
        case .setVolume(let value):
            updated.volume = min(max(value, 0), 100)
            if value > 0 { updated.muted = false }
        case .toggleMute:
            updated.muted.toggle()
        case .setBrightness(let value):
            if updated.brightness != nil { updated.brightness = min(max(value, 0), 1) }
        default:
            return
        }
        state = updated
    }

    // MARK: - Connecting

    private func connectTarget(waitForBonjour: Bool) {
        guard canConnect, let target else { return }
        reconnectWork?.cancel()
        connectingManualHost = nil

        switch target {
        case .saved(let id):
            guard let mac = savedMacs.first(where: { $0.id == id }) else {
                disconnect()
                return
            }
            macName = mac.name
            if let endpoint = browser.endpoint(for: id) {
                open(endpoint, remote: false)
            } else if waitForBonjour {
                // Bonjour results take a moment after launch; give the local network a chance first.
                phase = .connecting
                schedule(after: 1.5) { [weak self] in self?.connectTarget(waitForBonjour: false) }
            } else if let host = mac.remoteHost, let port = NWEndpoint.Port(rawValue: mac.port) {
                open(.hostPort(host: NWEndpoint.Host(host), port: port), remote: true)
            } else {
                phase = .unreachable
                scheduleReconnect()
            }

        case .discovered(let found):
            open(found.endpoint, remote: false)

        case .manual(let host, let port):
            guard let port = NWEndpoint.Port(rawValue: port) else { return }
            connectingManualHost = host
            open(.hostPort(host: NWEndpoint.Host(host), port: port), remote: true)
        }
    }

    private func open(_ endpoint: NWEndpoint, remote: Bool) {
        closeLink()
        if phase != .needsPIN && phase != .pairing {
            phase = .connecting
        }
        isRemote = remote

        let tcp = NWProtocolTCP.Options()
        tcp.connectionTimeout = 6
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.noDelay = true
        let parameters = NWParameters(tls: nil, tcp: tcp)

        let link = FramedConnection(NWConnection(to: endpoint, using: parameters))
        link.onFrame = { [weak self, weak link] data in
            guard let self, let link, link === self.link else { return }
            self.handle(data)
        }
        link.onClose = { [weak self, weak link] _ in
            guard let self, let link, link === self.link else { return }
            self.linkClosed()
        }
        self.link = link
        link.start()
    }

    private func closeLink() {
        let old = link
        link = nil
        hello = nil
        pendingToken = nil
        pendingPINKey = nil
        old?.close()
    }

    private func linkClosed() {
        link = nil
        hello = nil
        isUnlocking = false
        guard target != nil else {
            phase = .idle
            return
        }
        phase = isPairingFlow ? .connecting : .unreachable
        scheduleReconnect()
    }

    private func scheduleReconnect() {
        guard canConnect, target != nil else { return }
        let delay = min(pow(2.0, Double(retryCount)), 8)
        retryCount += 1
        schedule(after: delay) { [weak self] in self?.connectTarget(waitForBonjour: false) }
    }

    private func schedule(after delay: TimeInterval, _ block: @escaping () -> Void) {
        reconnectWork?.cancel()
        let work = DispatchWorkItem(block: block)
        reconnectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func browserChanged(_ found: [MacBrowser.Found]) {
        // The saved Mac just showed up on the local network: connect right away.
        guard isActive, link == nil, case .saved(let id) = target,
              found.contains(where: { $0.serverID == id }) else { return }
        retryCount = 0
        connectTarget(waitForBonjour: false)
    }

    // MARK: - Incoming

    private func handle(_ data: Data) {
        guard let link else { return }

        if phase == .connected {
            guard let message = try? Wire.decode(ServerMessage.self, from: data) else { return }
            switch message {
            case .state(let newState):
                state = newState
                macName = newState.name
                LiveActivityController.shared.sync(newState.nowPlaying, macName: newState.name)
            case .videoFrame(let frame):
                screenFeed.receive(frame)
            case .cursor(let x, let y):
                screenFeed.receiveCursor(x: x, y: y)
            case .screenStatus(let status):
                screenFeed.status = status
            case .notice(let notice):
                show(notice)
            case .unlockChallenge(let nonce):
                answerUnlockChallenge(nonce)
            case .unlockResult(let result):
                show(result)
            case .unlockReport(let report):
                banner = Banner(text: String(localized: "Mac: \(report)"), isWarning: true)
            }
            return
        }

        if hello == nil {
            guard let received = try? Wire.decode(Hello.self, from: data) else {
                link.close()
                return
            }
            guard received.version == RemoteProtocol.version else {
                banner = Banner(text: String(localized: "Please update the app on both devices."), isWarning: true)
                disconnect()
                return
            }
            hello = received
            macName = received.name
            if let token = Keychain.get(Keychain.tokenAccount(received.serverID)) {
                sendAuth(token)
            } else {
                phase = .needsPIN
                isPairingFlow = true
            }
            return
        }

        guard let response = try? Wire.decode(AuthResponse.self, from: data) else {
            link.close()
            return
        }
        if response.ok {
            completeAuth(response)
        } else {
            authFailed(response.failure)
        }
    }

    private func sendAuth(_ token: Data) {
        guard let hello, let link else { return }
        clientNonce = Crypto.randomData()
        pendingToken = token
        pendingPINKey = nil
        let request = AuthRequest(
            mode: .auth,
            clientID: ClientIdentity.id,
            clientName: Self.deviceName,
            nonce: clientNonce,
            proof: Crypto.proof(key: Crypto.key(fromToken: token), serverNonce: hello.nonce, clientNonce: clientNonce)
        )
        link.send(request, encrypted: false)
    }

    private func authFailed(_ failure: AuthFailure?) {
        switch failure {
        case .unknownDevice?:
            // The Mac forgot this iPhone (or it's a different Mac): pair again.
            if let hello { Keychain.delete(Keychain.tokenAccount(hello.serverID)) }
            pendingToken = nil
            phase = .needsPIN
            isPairingFlow = true
        case .wrongPIN?:
            pinError = String(localized: "Wrong PIN. Check the Mac's menu bar and try again.")
            phase = .needsPIN
        case .tooManyAttempts?:
            pinError = String(localized: "Too many wrong tries. The Mac created a new PIN.")
            phase = .needsPIN
        default:
            link?.close()
        }
    }

    private func completeAuth(_ response: AuthResponse) {
        guard let hello, let link else { return }
        var token = pendingToken
        if let sealed = response.sealedToken, let pinKey = pendingPINKey {
            let wrapKey = Crypto.derive(pinKey, serverNonce: hello.nonce, clientNonce: clientNonce, purpose: "pair")
            guard let opened = try? Crypto.open(sealed, key: wrapKey) else {
                link.close()
                return
            }
            token = opened
            Keychain.set(opened, for: Keychain.tokenAccount(hello.serverID))
        }
        guard let token else {
            link.close()
            return
        }

        link.sessionKey = Crypto.derive(Crypto.key(fromToken: token), serverNonce: hello.nonce, clientNonce: clientNonce, purpose: "session")
        pendingToken = nil
        pendingPINKey = nil
        pinError = nil
        isPairingFlow = false
        remember(hello)
        target = .saved(hello.serverID)
        MacStore.lastMacID = hello.serverID
        retryCount = 0
        phase = .connected
        if screenFeed.isWatching {
            send(.startScreen(screenFeed.quality))
        }
    }

    private func remember(_ hello: Hello) {
        var mac = savedMacs.first { $0.id == hello.serverID } ?? SavedMac(id: hello.serverID, name: hello.name)
        mac.name = hello.name
        if let tailscale = hello.addresses.first(where: isTailscaleAddress) {
            mac.tailscaleHost = tailscale
        }
        if let manual = connectingManualHost {
            mac.manualHost = manual
        }
        if let index = savedMacs.firstIndex(where: { $0.id == mac.id }) {
            savedMacs[index] = mac
        } else {
            savedMacs.append(mac)
        }
        MacStore.save(savedMacs)
    }

    private func show(_ notice: Notice) {
        let text: String
        var isWarning = false
        switch notice {
        case .goingToSleep:
            text = String(localized: "Mac is going to sleep")
        case .displayOff:
            text = String(localized: "Display turned off")
        case .lockingScreen:
            text = String(localized: "Mac locked")
        case .restarting:
            text = String(localized: "Mac is restarting")
        case .shuttingDown:
            text = String(localized: "Mac is shutting down")
        case .accessibilityNeeded:
            text = String(localized: "Turn on Accessibility for MacRemoteHelper on your Mac (needed for mouse, keyboard and play/pause).")
            isWarning = true
        case .brightnessUnavailable:
            text = String(localized: "Brightness works only on the built-in display.")
            isWarning = true
        case .actionFailed:
            text = String(localized: "The Mac couldn't do that. Check the permission prompt on your Mac.")
            isWarning = true
        case .unlockKeyRegistered:
            text = String(localized: "Face ID unlock is ready")
        }
        banner = Banner(text: text, isWarning: isWarning)
    }
}
