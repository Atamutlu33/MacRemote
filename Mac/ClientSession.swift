import Foundation
import CryptoKit

/// One connected iPhone: runs the handshake, then relays commands.
final class ClientSession {
    private let link: FramedConnection
    private weak var server: RemoteServer?
    private let serverNonce = Crypto.randomData()
    private var timeout: DispatchWorkItem?

    private(set) var isAuthenticated = false
    private(set) var clientID: String?
    private(set) var clientName: String?
    private var unlockNonce: (value: Data, created: Date)?
    /// The iPhone has the Screen tab open.
    var wantsScreen = false

    init(link: FramedConnection, server: RemoteServer) {
        self.link = link
        self.server = server
    }

    func start() {
        link.onReady = { [weak self] in self?.sendHello() }
        link.onFrame = { [weak self] data in self?.handle(data) }
        link.onClose = { [weak self] _ in
            guard let self else { return }
            self.timeout?.cancel()
            self.server?.sessionClosed(self)
        }

        // Unauthenticated connections get a few minutes (enough to type the PIN), then they're dropped.
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isAuthenticated else { return }
            self.link.close()
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: work)

        link.start()
    }

    func send(_ message: ServerMessage) {
        guard isAuthenticated else { return }
        link.send(message)
    }

    func close() {
        link.close()
    }

    /// How many video frames may be on their way before the Mac waits (keeps the delay short).
    private static let frameWindow: UInt32 = 6
    private var lastSentSeq: UInt32 = 0
    private var lastAckedSeq: UInt32 = 0
    private var waitingForKeyframe = true

    enum VideoSendResult { case sent, skipped, congested }

    /// Sends a video frame unless the link is behind; then it waits for the next full frame.
    func sendVideo(_ frame: VideoFrame) -> VideoSendResult {
        guard isAuthenticated, wantsScreen else { return .skipped }
        let inFlight = lastSentSeq &- lastAckedSeq
        if waitingForKeyframe {
            guard frame.keyframe, inFlight < Self.frameWindow / 2 else { return .skipped }
            waitingForKeyframe = false
        } else if inFlight >= Self.frameWindow {
            waitingForKeyframe = true
            return .congested
        }
        lastSentSeq = frame.seq
        link.send(ServerMessage.videoFrame(frame))
        return .sent
    }

    func ackFrame(_ seq: UInt32) {
        // Ignore acks from an older stream.
        if seq &- lastAckedSeq < 1_000_000 { lastAckedSeq = seq }
    }

    /// Start over (new stream, or the iPhone asked for a full frame).
    func resetVideo() {
        waitingForKeyframe = true
        lastAckedSeq = lastSentSeq
    }

    /// True when the iPhone still needs a keyframe.
    var needsKeyframe: Bool { wantsScreen && waitingForKeyframe }

    /// One-time challenge for Face ID unlock, valid for 30 seconds.
    func makeUnlockNonce() -> Data {
        let nonce = Crypto.randomData()
        unlockNonce = (nonce, Date())
        return nonce
    }

    func takeUnlockNonce() -> Data? {
        defer { unlockNonce = nil }
        guard let pending = unlockNonce, Date().timeIntervalSince(pending.created) < 30 else { return nil }
        return pending.value
    }

    // MARK: - Private

    private func sendHello() {
        guard let server else { return }
        server.refreshAddresses()
        let hello = Hello(
            version: RemoteProtocol.version,
            serverID: server.store.serverID,
            name: server.macName,
            nonce: serverNonce,
            addresses: server.addresses
        )
        link.send(hello, encrypted: false)
    }

    private func handle(_ data: Data) {
        guard let server else { return }

        if isAuthenticated {
            guard let message = try? Wire.decode(ClientMessage.self, from: data) else { return }
            switch message {
            case .command(let command):
                server.handle(command, from: self)
            }
            return
        }

        guard let request = try? Wire.decode(AuthRequest.self, from: data), request.nonce.count == 32 else {
            reject(.badRequest)
            closeSoon()
            return
        }

        switch request.mode {
        case .auth:
            guard let token = server.store.token(for: request.clientID),
                  Crypto.isValidProof(request.proof, key: Crypto.key(fromToken: token), serverNonce: serverNonce, clientNonce: request.nonce)
            else {
                reject(.unknownDevice)
                return
            }
            _ = server.store.pair(clientID: request.clientID, name: request.clientName) // keeps the name fresh
            accept(token: token, request: request, sealedToken: nil)

        case .pair:
            switch server.verifyPairing(proof: request.proof, serverNonce: serverNonce, clientNonce: request.nonce) {
            case .ok(let pinKey):
                let token = server.store.pair(clientID: request.clientID, name: request.clientName)
                let wrapKey = Crypto.derive(pinKey, serverNonce: serverNonce, clientNonce: request.nonce, purpose: "pair")
                guard let sealed = try? Crypto.seal(token, key: wrapKey) else {
                    reject(.badRequest)
                    return
                }
                accept(token: token, request: request, sealedToken: sealed)
            case .wrong:
                reject(.wrongPIN)
            case .tooManyAttempts:
                reject(.tooManyAttempts)
                closeSoon()
            }
        }
    }

    private func reject(_ failure: AuthFailure) {
        link.send(AuthResponse(ok: false, failure: failure, sealedToken: nil), encrypted: false)
    }

    private func accept(token: Data, request: AuthRequest, sealedToken: Data?) {
        link.send(AuthResponse(ok: true, failure: nil, sealedToken: sealedToken), encrypted: false)
        link.sessionKey = Crypto.derive(Crypto.key(fromToken: token), serverNonce: serverNonce, clientNonce: request.nonce, purpose: "session")
        isAuthenticated = true
        clientID = request.clientID
        clientName = request.clientName
        timeout?.cancel()
        server?.sessionAuthenticated(self)
    }

    private func closeSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.link.close()
        }
    }
}
