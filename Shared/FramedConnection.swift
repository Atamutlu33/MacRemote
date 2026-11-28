import Foundation
import Network
import CryptoKit

/// Length-prefixed frames: 4-byte big-endian length followed by the payload.
enum Frame {
    static func encode(_ payload: Data) -> Data {
        var data = withUnsafeBytes(of: UInt32(payload.count).bigEndian) { Data($0) }
        data.append(payload)
        return data
    }
}

struct FrameReader {
    private var buffer = Data()

    mutating func append(_ data: Data) {
        buffer.append(data)
    }

    mutating func next() throws -> Data? {
        guard buffer.count >= 4 else { return nil }
        let header = [UInt8](buffer.prefix(4))
        let length = Int(header[0]) << 24 | Int(header[1]) << 16 | Int(header[2]) << 8 | Int(header[3])
        guard length <= RemoteProtocol.maxFrameSize else { throw WireError.frameTooLarge }
        guard buffer.count >= 4 + length else { return nil }
        let payload = Data(buffer.dropFirst(4).prefix(length))
        buffer = Data(buffer.dropFirst(4 + length))
        return payload
    }
}

/// Wraps an NWConnection: framing, optional AES-GCM encryption, single close callback.
/// Everything runs on the main queue.
final class FramedConnection {
    let connection: NWConnection
    /// Once set, every frame in both directions is encrypted with this key.
    var sessionKey: SymmetricKey?

    var onReady: (() -> Void)?
    var onFrame: ((Data) -> Void)?
    var onClose: ((Error?) -> Void)?

    private var reader = FrameReader()
    private(set) var isClosed = false

    init(_ connection: NWConnection) {
        self.connection = connection
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.onReady?()
                self.receiveNext()
            case .failed(let error):
                self.close(error)
            case .waiting(let error):
                self.close(error)
            case .cancelled:
                self.close(nil)
            default:
                break
            }
        }
        connection.start(queue: .main)
    }

    func send<T: Encodable>(_ value: T, encrypted: Bool = true, completion: (() -> Void)? = nil) {
        guard !isClosed else { return }
        do {
            var payload = try Wire.encode(value)
            if encrypted, let key = sessionKey {
                payload = try Crypto.seal(payload, key: key)
            }
            connection.send(content: Frame.encode(payload), completion: .contentProcessed { [weak self] error in
                if let error { self?.close(error) }
                completion?()
            })
        } catch {
            close(error)
        }
    }

    func close(_ error: Error? = nil) {
        guard !isClosed else { return }
        isClosed = true
        connection.stateUpdateHandler = nil
        connection.cancel()
        let callback = onClose
        onReady = nil
        onFrame = nil
        onClose = nil
        callback?(error)
    }

    private func receiveNext() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self, !self.isClosed else { return }
            if let data, !data.isEmpty {
                self.reader.append(data)
                do {
                    while let frame = try self.reader.next() {
                        let payload: Data
                        if let key = self.sessionKey {
                            payload = try Crypto.open(frame, key: key)
                        } else {
                            payload = frame
                        }
                        self.onFrame?(payload)
                        if self.isClosed { return }
                    }
                } catch {
                    self.close(error)
                    return
                }
            }
            if isComplete || error != nil {
                self.close(error)
                return
            }
            self.receiveNext()
        }
    }
}
