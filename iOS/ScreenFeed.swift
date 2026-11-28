import Combine
import UIKit

/// Receives the Mac's screen frames and decodes them off the main thread.
final class ScreenFeed: ObservableObject {
    @Published var status: ScreenStatus?
    @Published private(set) var hasFrame = false
    /// Width / height of the Mac's display.
    @Published private(set) var aspect: CGFloat = 16.0 / 10.0
    /// Frames shown during the last second.
    @Published private(set) var fps = 0

    /// Every decoded frame, for the viewer (SwiftUI never sees these).
    let frames = PassthroughSubject<UIImage, Never>()
    private(set) var latest: UIImage?
    /// The Screen tab is open, so the stream should run (and restart after reconnecting).
    var isWatching = false

    private let decodeQueue = DispatchQueue(label: "MacRemote.screenDecode", qos: .userInteractive)
    private var isDecoding = false
    private var frameCount = 0
    private var countStart = Date()

    /// Main queue.
    func receive(_ frame: ScreenFrame) {
        guard isWatching, !isDecoding else { return }
        isDecoding = true
        decodeQueue.async { [weak self] in
            let image = UIImage(data: frame.jpeg)?.preparingForDisplay()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isDecoding = false
                guard let image, self.isWatching else { return }
                self.show(image)
            }
        }
    }

    func reset() {
        latest = nil
        hasFrame = false
        status = nil
        fps = 0
        frameCount = 0
        countStart = Date()
    }

    private func show(_ image: UIImage) {
        latest = image
        frames.send(image)
        if !hasFrame { hasFrame = true }
        if status != nil { status = nil }
        if image.size.height > 0 {
            let newAspect = image.size.width / image.size.height
            if abs(newAspect - aspect) > 0.01 { aspect = newAspect }
        }
        frameCount += 1
        let elapsed = Date().timeIntervalSince(countStart)
        if elapsed >= 1 {
            let value = Int((Double(frameCount) / elapsed).rounded())
            if value != fps { fps = value }
            frameCount = 0
            countStart = Date()
        }
    }
}
