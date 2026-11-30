import AVFoundation
import Combine
import SwiftUI
import UIKit

/// Full-screen Mac screen that works like a touch screen with a Mac trackpad's gestures.
///
/// 1 finger: tap = click there (twice = double click) · drag = pointer follows the finger ·
///           tap, then touch again and drag = drag (move/select) · hold = right click
/// 2 fingers: scroll the Mac (with momentum) · fast sideways swipe = back/forward · tap = right click ·
///            pinch = zoom the picture on the iPhone (move while pinching to pan)
/// 3 fingers: up Mission Control · down App Exposé · sideways switch Spaces · tap Look Up
/// 4 fingers: pinch in Launchpad · spread Show Desktop
struct ScreenTouchSurface: UIViewRepresentable {
    let feed: ScreenFeed
    var naturalScrolling: Bool
    var fitToken: Int
    var send: (Command) -> Void
    var onTouch: () -> Void
    var onZoom: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> ScreenTouchView {
        let view = ScreenTouchView(feed: feed)
        context.coordinator.fitToken = fitToken
        return view
    }

    func updateUIView(_ view: ScreenTouchView, context: Context) {
        view.naturalScrolling = naturalScrolling
        view.send = send
        view.onTouch = onTouch
        view.onZoom = onZoom
        if context.coordinator.fitToken != fitToken {
            context.coordinator.fitToken = fitToken
            view.fit()
        }
    }

    final class Coordinator {
        var fitToken = 0
    }
}

final class ScreenTouchView: UIView {
    var naturalScrolling = true
    var send: ((Command) -> Void)?
    var onTouch: (() -> Void)?
    var onZoom: ((CGFloat) -> Void)?

    private let videoView = VideoDisplayView()
    private let cursorLayer = CursorLayer()
    private weak var feed: ScreenFeed?
    private var aspect: CGFloat = 16.0 / 10.0
    private var subscriptions: Set<AnyCancellable> = []

    // Picture zoom (iPhone only).
    private var zoom: CGFloat = 1
    private var offset = CGPoint.zero
    private var pinchStart: (zoom: CGFloat, offset: CGPoint, centroid: CGPoint, spread: CGFloat)?

    // Pointer.
    private var cursorPoint: CGPoint?
    private var localCursorUntil = Date.distantPast
    private var pendingMove: CGPoint?

    // Gesture state (same model as the Trackpad tab).
    private enum Mode { case idle, pointer, drag, scroll, pinch, done }
    private var activeTouches: [UITouch] = []
    private var mode: Mode = .idle
    private var gestureStart: TimeInterval = 0
    private var maxTouches = 0
    private var tapFingers = 0
    private var startCentroid = CGPoint.zero
    private var lastCentroid = CGPoint.zero
    private var startSpread: CGFloat = 0
    private var travelled: CGFloat = 0
    private var totalScroll = CGVector.zero
    private var firstPoint: CGPoint?

    private var lastTapTime: TimeInterval = 0
    private var lastTapLocation = CGPoint.zero
    private var tapCount = 0
    private var dragArmed = false
    private var holdWork: DispatchWorkItem?

    private var pendingScroll = CGVector.zero
    private var scrollSamples: [(time: TimeInterval, delta: CGVector)] = []
    private var momentum = CGVector.zero
    private var lastFrame: CFTimeInterval = 0
    private var displayLink: CADisplayLink?

    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)

    init(feed: ScreenFeed) {
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .black
        clipsToBounds = true

        videoView.feed = feed
        self.feed = feed
        addSubview(videoView)
        layer.addSublayer(cursorLayer)

        aspect = feed.aspect
        feed.$aspect
            .removeDuplicates()
            .sink { [weak self] value in
                self?.aspect = value
                self?.setNeedsLayout()
            }
            .store(in: &subscriptions)
        cursorPoint = feed.lastCursor
        feed.cursor
            .sink { [weak self] point in
                guard let self, Date() > self.localCursorUntil else { return }
                self.cursorPoint = point
                self.updateCursor()
            }
            .store(in: &subscriptions)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        if window != nil {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    // MARK: - Layout & zoom

    private var fittedSize: CGSize {
        AVMakeRect(aspectRatio: CGSize(width: aspect, height: 1), insideRect: bounds).size
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        applyTransform()
    }

    func fit() {
        UIView.animate(withDuration: 0.25) {
            self.zoom = 1
            self.offset = .zero
            self.applyTransform()
        }
        onZoom?(1)
    }

    private func applyTransform() {
        let size = fittedSize
        videoView.transform = .identity
        videoView.bounds = CGRect(origin: .zero, size: size)
        videoView.center = CGPoint(x: bounds.midX + offset.x, y: bounds.midY + offset.y)
        videoView.transform = CGAffineTransform(scaleX: zoom, y: zoom)
        updateCursor()
    }

    /// Keeps the zoomed picture covering the screen (no empty edges beyond the fitted size).
    private func clampedOffset(_ proposed: CGPoint, zoom: CGFloat) -> CGPoint {
        let size = fittedSize
        let maxX = max(0, (size.width * zoom - bounds.width) / 2)
        let maxY = max(0, (size.height * zoom - bounds.height) / 2)
        return CGPoint(x: min(max(proposed.x, -maxX), maxX), y: min(max(proposed.y, -maxY), maxY))
    }

    // MARK: - Pointer

    private func normalized(_ location: CGPoint) -> CGPoint {
        let point = convert(location, to: videoView)
        let size = videoView.bounds.size
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGPoint(x: min(max(point.x / size.width, 0), 1), y: min(max(point.y / size.height, 0), 1))
    }

    private func updateCursor() {
        guard let point = cursorPoint, (0...1).contains(point.x), (0...1).contains(point.y) else {
            cursorLayer.place(at: nil)
            return
        }
        let size = videoView.bounds.size
        let inSelf = videoView.convert(CGPoint(x: point.x * size.width, y: point.y * size.height), to: self)
        // Real size: the Mac pointer is ~18 Mac points tall, scaled like the picture (zoom included).
        let shownWidth = videoView.frame.width
        let height = 18 * shownWidth / max(feed?.pointWidth ?? 1440, 1)
        cursorLayer.place(at: bounds.contains(inSelf) ? inSelf : nil, height: height)
    }

    /// Moves the drawn pointer at once and queues the move for the Mac (sent on the next frame).
    private func pointTo(_ location: CGPoint) {
        let point = normalized(location)
        cursorPoint = point
        localCursorUntil = Date().addingTimeInterval(0.35)
        updateCursor()
        pendingMove = point
    }

    private func flushMove() {
        guard let point = pendingMove else { return }
        pendingMove = nil
        send?(.moveTo(x: point.x, y: point.y))
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let now = CACurrentMediaTime()
        momentum = .zero
        onTouch?()
        let live = event?.touches(for: self) ?? touches
        activeTouches.removeAll { touch in
            touch.phase == .ended || touch.phase == .cancelled || !live.contains(touch)
        }
        if activeTouches.isEmpty {
            gestureStart = now
            maxTouches = 0
            tapFingers = 0
            travelled = 0
            totalScroll = .zero
            scrollSamples.removeAll()
            mode = .idle
            pinchStart = nil
            firstPoint = touches.first?.location(in: self)
            dragArmed = touches.count == 1 && tapCount > 0 && now - lastTapTime < 0.3
        }
        for touch in touches where !activeTouches.contains(touch) {
            activeTouches.append(touch)
        }
        maxTouches = max(maxTouches, activeTouches.count)
        if now - gestureStart < 0.12 {
            tapFingers = max(tapFingers, activeTouches.count)
        }
        resetBaseline()

        holdWork?.cancel()
        if activeTouches.count == 1, let location = firstPoint {
            pointTo(location)
            if !dragArmed {
                // Hold still: right click.
                let work = DispatchWorkItem { [weak self] in
                    guard let self, self.activeTouches.count == 1, self.mode == .idle, self.travelled < 10 else { return }
                    self.mode = .done
                    let point = self.normalized(location)
                    self.flushMove()
                    self.send?(.clickAt(x: point.x, y: point.y, button: .right, count: 1))
                    self.mediumHaptic.impactOccurred()
                }
                holdWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            }
        } else if activeTouches.count >= 2, mode != .drag, mode != .done {
            mode = .idle
        }
        lightHaptic.prepare()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !activeTouches.isEmpty else { return }
        let centroid = currentCentroid()
        let delta = CGVector(dx: centroid.x - lastCentroid.x, dy: centroid.y - lastCentroid.y)
        lastCentroid = centroid
        travelled += hypot(delta.dx, delta.dy)
        if travelled > 10 { holdWork?.cancel() }

        switch activeTouches.count {
        case 1:
            handleOneFinger(at: centroid)
        case 2:
            handleTwoFingers(delta: delta, centroid: centroid)
        case 3:
            handleThreeFingers(centroid: centroid)
        default:
            handleFourFingers()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    private func finish(_ touches: Set<UITouch>) {
        activeTouches.removeAll { touches.contains($0) }
        if !activeTouches.isEmpty {
            resetBaseline()
            pinchStart = nil
            return
        }
        holdWork?.cancel()

        let now = CACurrentMediaTime()
        let duration = now - gestureStart
        let isTap = travelled < 10 && duration < 0.3
        let location = touches.first?.location(in: self) ?? lastCentroid

        if mode == .drag {
            flushMove()
            send?(.mouseButton(.left, isDown: false))
        } else if mode == .done {
            // Already handled (hold, 3/4-finger gesture).
        } else if isTap {
            handleTap(fingers: min(maxTouches, tapFingers), at: location, time: now)
        } else if mode == .scroll && maxTouches == 2 {
            endScroll(at: now)
        }
        flushMove()
        mode = .idle
        dragArmed = false
        pinchStart = nil
    }

    // MARK: - Gestures

    private func handleOneFinger(at location: CGPoint) {
        switch mode {
        case .idle, .pointer:
            if dragArmed && travelled > 4 {
                // Tap, then touch again and move: press and drag (move a window, select text).
                mode = .drag
                tapCount = 0
                flushMove()
                send?(.mouseButton(.left, isDown: true))
                lightHaptic.impactOccurred()
            } else if travelled > 4 {
                mode = .pointer
            }
            pointTo(location)
        case .drag:
            pointTo(location)
        default:
            break // a finger left a multi-finger gesture; ignore the rest
        }
    }

    private func handleTwoFingers(delta: CGVector, centroid: CGPoint) {
        let spread = currentSpread()
        if mode == .idle || mode == .pointer {
            let spreadChange = abs(spread - startSpread)
            let centroidMove = hypot(centroid.x - startCentroid.x, centroid.y - startCentroid.y)
            if spreadChange > 24 && spreadChange > centroidMove * 1.2 {
                mode = .pinch
                pinchStart = (zoom, offset, centroid, max(spread, 1))
            } else if centroidMove > 6 {
                mode = .scroll
            }
        }

        switch mode {
        case .scroll:
            let direction: CGFloat = naturalScrolling ? 1 : -1
            let scroll = CGVector(dx: delta.dx * 2.4 * direction, dy: delta.dy * 2.4 * direction)
            pendingScroll.dx += scroll.dx
            pendingScroll.dy += scroll.dy
            totalScroll.dx += delta.dx
            totalScroll.dy += delta.dy
            scrollSamples.append((CACurrentMediaTime(), scroll))
            if scrollSamples.count > 12 { scrollSamples.removeFirst() }
        case .pinch:
            guard let start = pinchStart else { return }
            let newZoom = min(max(start.zoom * spread / start.spread, 1), 6)
            // Keep the picture point that was under the fingers under them (pinch + pan).
            let center = CGPoint(x: bounds.midX, y: bounds.midY)
            let anchor = CGPoint(x: (start.centroid.x - center.x - start.offset.x) / start.zoom,
                                 y: (start.centroid.y - center.y - start.offset.y) / start.zoom)
            let proposed = CGPoint(x: centroid.x - center.x - anchor.x * newZoom,
                                   y: centroid.y - center.y - anchor.y * newZoom)
            zoom = newZoom
            offset = clampedOffset(proposed, zoom: newZoom)
            applyTransform()
            onZoom?(zoom)
        default:
            break
        }
    }

    private func handleThreeFingers(centroid: CGPoint) {
        guard mode != .done else { return }
        let dx = centroid.x - startCentroid.x
        let dy = centroid.y - startCentroid.y
        guard max(abs(dx), abs(dy)) > 45 else { return }
        mode = .done
        if abs(dy) > abs(dx) {
            fireGesture(dy < 0 ? .missionControl : .appExpose)
        } else {
            fireGesture(dx < 0 ? .spaceRight : .spaceLeft)
        }
    }

    private func handleFourFingers() {
        guard mode != .done, startSpread > 0 else { return }
        let ratio = currentSpread() / startSpread
        if ratio < 0.65 {
            mode = .done
            fireGesture(.launchpad)
        } else if ratio > 1.45 {
            mode = .done
            fireGesture(.showDesktop)
        }
    }

    private func handleTap(fingers: Int, at location: CGPoint, time: TimeInterval) {
        switch fingers {
        case 1:
            let isRepeat = time - lastTapTime < 0.35 && hypot(location.x - lastTapLocation.x, location.y - lastTapLocation.y) < 40
            tapCount = isRepeat ? min(tapCount + 1, 3) : 1
            lastTapTime = time
            lastTapLocation = location
            let point = normalized(location)
            pendingMove = nil
            send?(.clickAt(x: point.x, y: point.y, button: .left, count: tapCount))
            lightHaptic.impactOccurred()
        case 2:
            let point = normalized(startCentroid)
            send?(.clickAt(x: point.x, y: point.y, button: .right, count: 1))
            lightHaptic.impactOccurred()
        case 3:
            fireGesture(.lookUp)
        default:
            break
        }
    }

    private func endScroll(at now: TimeInterval) {
        let recent = scrollSamples.filter { now - $0.time < 0.1 }
        guard let first = recent.first else { return }
        let span = CGFloat(max(now - first.time, 1.0 / 120.0))
        let sum = recent.reduce(CGVector.zero) { CGVector(dx: $0.dx + $1.delta.dx, dy: $0.dy + $1.delta.dy) }
        let velocity = CGVector(dx: sum.dx / span, dy: sum.dy / span)
        if abs(velocity.dx) > 1800 && abs(velocity.dx) > abs(velocity.dy) * 2 && abs(totalScroll.dx) > 50 {
            fireGesture(totalScroll.dx > 0 ? .back : .forward)
            return
        }
        if hypot(velocity.dx, velocity.dy) > 300 {
            momentum = velocity
        }
    }

    private func fireGesture(_ gesture: TrackpadGesture) {
        send?(.gesture(gesture))
        mediumHaptic.impactOccurred()
    }

    // MARK: - Frame loop

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = CGFloat(lastFrame == 0 ? 1.0 / 60.0 : min(now - lastFrame, 0.05))
        lastFrame = now

        flushMove()

        if momentum.dx != 0 || momentum.dy != 0 {
            pendingScroll.dx += momentum.dx * dt
            pendingScroll.dy += momentum.dy * dt
            let decay = CGFloat(pow(0.94, Double(dt) * 60))
            momentum.dx *= decay
            momentum.dy *= decay
            if hypot(momentum.dx, momentum.dy) < 25 { momentum = .zero }
        }
        if abs(pendingScroll.dx) >= 0.5 || abs(pendingScroll.dy) >= 0.5 {
            send?(.scroll(dx: Double(pendingScroll.dx), dy: Double(pendingScroll.dy)))
            pendingScroll = .zero
        }
    }

    // MARK: - Geometry

    private func resetBaseline() {
        let centroid = currentCentroid()
        startCentroid = centroid
        lastCentroid = centroid
        startSpread = currentSpread()
    }

    private func currentCentroid() -> CGPoint {
        guard !activeTouches.isEmpty else { return .zero }
        let points = activeTouches.map { $0.location(in: self) }
        let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
        return CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count))
    }

    private func currentSpread() -> CGFloat {
        guard activeTouches.count >= 2 else { return 0 }
        let center = currentCentroid()
        let distances = activeTouches.map { touch -> CGFloat in
            let p = touch.location(in: self)
            return hypot(p.x - center.x, p.y - center.y)
        }
        return distances.reduce(0, +) / CGFloat(distances.count)
    }
}
