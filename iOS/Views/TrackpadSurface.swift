import SwiftUI
import UIKit

/// Multi-touch surface that behaves like a Mac trackpad.
///
/// 1 finger: move pointer · tap: click · double tap: double click · tap then drag: drag
/// 2 fingers: scroll (with momentum) · tap: right click · pinch: zoom · fast horizontal swipe: back/forward
/// 3 fingers: up Mission Control · down App Exposé · left/right switch Spaces · tap: Look Up
/// 4 fingers: pinch in Launchpad · spread Show Desktop
final class TrackpadView: UIView {
    var sensitivity: CGFloat = 1.6
    var naturalScrolling = true
    var send: ((Command) -> Void)?
    var onGesture: ((TrackpadGesture) -> Void)?
    var onTouch: (() -> Void)?

    private enum Mode {
        case idle
        case pointer
        case drag
        case scroll
        case pinch
        case done
    }

    private var activeTouches: [UITouch] = []
    private var mode: Mode = .idle
    private var gestureStart: TimeInterval = 0
    private var maxTouches = 0
    private var tapFingers = 0
    private var startCentroid = CGPoint.zero
    private var lastCentroid = CGPoint.zero
    private var startSpread: CGFloat = 0
    private var pinchBaseline: CGFloat = 0
    private var travelled: CGFloat = 0
    private var totalScroll = CGVector.zero

    private var lastTapTime: TimeInterval = 0
    private var lastTapLocation = CGPoint.zero
    private var tapCount = 0
    private var dragArmed = false

    private var pendingMove = CGVector.zero
    private var pendingScroll = CGVector.zero
    private var scrollSamples: [(time: TimeInterval, delta: CGVector)] = []
    private var momentum = CGVector.zero
    private var lastFrame: CFTimeInterval = 0
    private var displayLink: CADisplayLink?

    private var touchLayers: [ObjectIdentifier: CALayer] = [:]
    private let lightHaptic = UIImpactFeedbackGenerator(style: .light)
    private let mediumHaptic = UIImpactFeedbackGenerator(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        if window != nil {
            let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
    }

    // MARK: - Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let now = CACurrentMediaTime()
        momentum = .zero
        onTouch?()
        // Drop touches that already ended but never reported it, so a stale finger
        // can't turn the next one-finger tap into a "two-finger" right click.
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
            dragArmed = touches.count == 1 && tapCount > 0 && now - lastTapTime < 0.3
        }
        for touch in touches where !activeTouches.contains(touch) {
            activeTouches.append(touch)
            addGlow(for: touch)
        }
        maxTouches = max(maxTouches, activeTouches.count)
        // Fingers that landed within 0.12 s of the first one count for multi-finger taps.
        if now - gestureStart < 0.12 {
            tapFingers = max(tapFingers, activeTouches.count)
        }
        resetBaseline()
        if activeTouches.count >= 2 && mode != .drag && mode != .done {
            mode = .idle
        }
        lightHaptic.prepare()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { moveGlow(for: touch) }
        guard !activeTouches.isEmpty else { return }

        let centroid = currentCentroid()
        let delta = CGVector(dx: centroid.x - lastCentroid.x, dy: centroid.y - lastCentroid.y)
        lastCentroid = centroid
        travelled += hypot(delta.dx, delta.dy)

        switch activeTouches.count {
        case 1:
            handleOneFinger(delta: delta)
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
        for touch in touches { removeGlow(for: touch) }
        activeTouches.removeAll { touches.contains($0) }
        if !activeTouches.isEmpty {
            resetBaseline()
            return
        }

        let now = CACurrentMediaTime()
        let duration = now - gestureStart
        let isTap = travelled < 10 && duration < 0.3

        if mode == .drag {
            send?(.mouseButton(.left, isDown: false))
        } else if isTap {
            handleTap(fingers: min(maxTouches, tapFingers), at: touches.first?.location(in: self) ?? .zero, time: now)
        } else if mode == .scroll && maxTouches == 2 {
            endScroll(at: now)
        }

        mode = .idle
        dragArmed = false
    }

    // MARK: - Gesture handling

    private func handleOneFinger(delta: CGVector) {
        switch mode {
        case .idle, .pointer:
            if dragArmed && travelled > 4 {
                // Tap, then touch again and move: drag (like "tap to drag" on a Mac).
                mode = .drag
                tapCount = 0
                send?(.mouseButton(.left, isDown: true))
                lightHaptic.impactOccurred()
            } else {
                mode = .pointer
            }
            addPointer(delta)
        case .drag:
            addPointer(delta)
        default:
            break // a finger left a multi-finger gesture; ignore the rest
        }
    }

    private func addPointer(_ delta: CGVector) {
        let speed = hypot(delta.dx, delta.dy)
        let acceleration = 1 + min(speed / 10, 2.2)
        let factor = sensitivity * acceleration
        pendingMove.dx += delta.dx * factor
        pendingMove.dy += delta.dy * factor
    }

    private func handleTwoFingers(delta: CGVector, centroid: CGPoint) {
        let spread = currentSpread()
        if mode == .idle || mode == .pointer {
            let spreadChange = abs(spread - startSpread)
            let centroidMove = hypot(centroid.x - startCentroid.x, centroid.y - startCentroid.y)
            if spreadChange > 28 && spreadChange > centroidMove * 1.2 {
                mode = .pinch
                pinchBaseline = spread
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
            guard pinchBaseline > 0 else { return }
            let ratio = spread / pinchBaseline
            if ratio > 1.35 {
                fireGesture(.zoomIn)
                pinchBaseline = spread
            } else if ratio < 0.74 {
                fireGesture(.zoomOut)
                pinchBaseline = spread
            }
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
            // Fingers moving left reveal the Space on the right, like on a Mac.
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
            send?(.click(.left, count: tapCount))
            lightHaptic.impactOccurred()
        case 2:
            send?(.click(.right, count: 1))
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

        // Fast horizontal two-finger swipe: back / forward, like on a Mac.
        if abs(velocity.dx) > 1800 && abs(velocity.dx) > abs(velocity.dy) * 2 && abs(totalScroll.dx) > 50 {
            fireGesture(totalScroll.dx > 0 ? .back : .forward)
            return
        }
        if hypot(velocity.dx, velocity.dy) > 300 {
            momentum = CGVector(dx: velocity.dx, dy: velocity.dy)
        }
    }

    private func fireGesture(_ gesture: TrackpadGesture) {
        send?(.gesture(gesture))
        onGesture?(gesture)
        mediumHaptic.impactOccurred()
    }

    // MARK: - Frame loop

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = CGFloat(lastFrame == 0 ? 1.0 / 60.0 : min(now - lastFrame, 0.05))
        lastFrame = now

        if pendingMove.dx != 0 || pendingMove.dy != 0 {
            send?(.mouseMove(dx: Double(pendingMove.dx), dy: Double(pendingMove.dy)))
            pendingMove = .zero
        }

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
        pinchBaseline = startSpread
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

    // MARK: - Finger glow

    private func addGlow(for touch: UITouch) {
        let glow = CALayer()
        glow.bounds = CGRect(x: 0, y: 0, width: 64, height: 64)
        glow.cornerRadius = 32
        glow.backgroundColor = UIColor(red: 1.0, green: 0.45, blue: 0.1, alpha: 0.18).cgColor
        glow.borderColor = UIColor(red: 1.0, green: 0.55, blue: 0.2, alpha: 0.6).cgColor
        glow.borderWidth = 1.5
        glow.shadowColor = UIColor(red: 1.0, green: 0.45, blue: 0.1, alpha: 1).cgColor
        glow.shadowRadius = 18
        glow.shadowOpacity = 0.9
        glow.shadowOffset = .zero
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.position = touch.location(in: self)
        layer.addSublayer(glow)
        CATransaction.commit()
        touchLayers[ObjectIdentifier(touch)] = glow
    }

    private func moveGlow(for touch: UITouch) {
        guard let glow = touchLayers[ObjectIdentifier(touch)] else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glow.position = touch.location(in: self)
        CATransaction.commit()
    }

    private func removeGlow(for touch: UITouch) {
        guard let glow = touchLayers.removeValue(forKey: ObjectIdentifier(touch)) else { return }
        CATransaction.begin()
        CATransaction.setCompletionBlock { glow.removeFromSuperlayer() }
        glow.opacity = 0
        glow.transform = CATransform3DMakeScale(1.4, 1.4, 1)
        CATransaction.commit()
    }
}

/// SwiftUI wrapper.
struct TrackpadSurface: UIViewRepresentable {
    var sensitivity: Double
    var naturalScrolling: Bool
    var send: (Command) -> Void
    var onGesture: (TrackpadGesture) -> Void
    var onTouch: () -> Void = {}

    func makeUIView(context: Context) -> TrackpadView {
        let view = TrackpadView()
        update(view)
        return view
    }

    func updateUIView(_ view: TrackpadView, context: Context) {
        update(view)
    }

    private func update(_ view: TrackpadView) {
        view.sensitivity = CGFloat(sensitivity)
        view.naturalScrolling = naturalScrolling
        view.send = send
        view.onGesture = onGesture
        view.onTouch = onTouch
    }
}
