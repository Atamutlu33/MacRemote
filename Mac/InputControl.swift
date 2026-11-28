import AppKit
import CoreGraphics

/// Turns trackpad and keyboard commands from the iPhone into real mouse and key events.
/// Needs the Accessibility permission.
final class InputControl {
    /// Private state: our events never pick up (or leave behind) modifier keys from other events.
    private let source = CGEventSource(stateID: .privateState)
    private var leftDown = false
    private var rightDown = false
    private var scrollRemainder = CGPoint.zero

    // MARK: - Mouse

    func move(dx: Double, dy: Double) {
        let target = clampToDisplays(CGPoint(x: currentLocation.x + dx, y: currentLocation.y + dy))
        let type: CGEventType
        let button: CGMouseButton
        if leftDown {
            type = .leftMouseDragged
            button = .left
        } else if rightDown {
            type = .rightMouseDragged
            button = .right
        } else {
            type = .mouseMoved
            button = .left
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: button) else { return }
        event.setIntegerValueField(.mouseEventDeltaX, value: Int64(dx.rounded()))
        event.setIntegerValueField(.mouseEventDeltaY, value: Int64(dy.rounded()))
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    /// Puts the pointer at an absolute screen point (from the Screen tab).
    func moveTo(_ point: CGPoint) {
        let target = clampToDisplays(point)
        let type: CGEventType = leftDown ? .leftMouseDragged : .mouseMoved
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: target, mouseButton: .left) else { return }
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    /// Moves to the point and clicks there.
    func click(_ button: MouseButton, count: Int, at point: CGPoint) {
        let target = clampToDisplays(point)
        moveTo(target)
        let clicks = min(max(count, 1), 3)
        postButton(button, isDown: true, clickState: clicks, at: target)
        postButton(button, isDown: false, clickState: clicks, at: target)
    }

    func button(_ button: MouseButton, isDown: Bool) {
        switch button {
        case .left: leftDown = isDown
        case .right: rightDown = isDown
        }
        postButton(button, isDown: isDown, clickState: 1)
    }

    func click(_ button: MouseButton, count: Int) {
        let clicks = min(max(count, 1), 3)
        postButton(button, isDown: true, clickState: clicks)
        postButton(button, isDown: false, clickState: clicks)
    }

    private func postButton(_ button: MouseButton, isDown: Bool, clickState: Int, at point: CGPoint? = nil) {
        let type: CGEventType
        let cgButton: CGMouseButton
        switch (button, isDown) {
        case (.left, true): type = .leftMouseDown; cgButton = .left
        case (.left, false): type = .leftMouseUp; cgButton = .left
        case (.right, true): type = .rightMouseDown; cgButton = .right
        case (.right, false): type = .rightMouseUp; cgButton = .right
        }
        guard let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point ?? currentLocation, mouseButton: cgButton) else { return }
        event.setIntegerValueField(.mouseEventClickState, value: Int64(clickState))
        // Explicitly no modifiers: a leftover Control would turn every click into a right click.
        event.flags = []
        event.post(tap: .cghidEventTap)
    }

    /// Pixel scrolling. Positive dy scrolls content down (like moving fingers down on a trackpad).
    func scroll(dx: Double, dy: Double) {
        scrollRemainder.x += dx
        scrollRemainder.y += dy
        let wheelY = Int32(scrollRemainder.y.rounded(.towardZero))
        let wheelX = Int32(scrollRemainder.x.rounded(.towardZero))
        guard wheelX != 0 || wheelY != 0 else { return }
        scrollRemainder.x -= Double(wheelX)
        scrollRemainder.y -= Double(wheelY)
        let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: wheelY, wheel2: wheelX, wheel3: 0)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }

    private var currentLocation: CGPoint {
        CGEvent(source: nil)?.location ?? .zero
    }

    private func clampToDisplays(_ point: CGPoint) -> CGPoint {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return point }
        let capacity = count
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(capacity))
        guard CGGetActiveDisplayList(capacity, &displays, &count) == .success else { return point }
        let rects = displays.prefix(Int(count)).map { CGDisplayBounds($0) }
        if rects.contains(where: { $0.contains(point) }) { return point }

        // Outside every screen: snap to the nearest point on the closest screen.
        var best = point
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for rect in rects {
            let clamped = CGPoint(
                x: min(max(point.x, rect.minX), rect.maxX - 1),
                y: min(max(point.y, rect.minY), rect.maxY - 1)
            )
            let distance = hypot(clamped.x - point.x, clamped.y - point.y)
            if distance < bestDistance {
                bestDistance = distance
                best = clamped
            }
        }
        return best
    }

    // MARK: - Keyboard

    /// Types arbitrary text (any language). Newlines and tabs become real key presses.
    func type(_ text: String) {
        for character in text {
            switch character {
            case "\n", "\r":
                press(keyCode: KeyCodes.returnKey, flags: [])
            case "\t":
                press(keyCode: KeyCodes.tab, flags: [])
            default:
                typeUnicode(String(character))
            }
        }
    }

    private func typeUnicode(_ string: String) {
        let units = Array(string.utf16)
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: isDown) else { continue }
            units.withUnsafeBufferPointer { buffer in
                event.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer.baseAddress)
            }
            event.flags = []
            event.post(tap: .cghidEventTap)
        }
    }

    func keyStroke(_ stroke: KeyStroke) {
        let flags = Self.flags(for: stroke.modifiers)
        if let special = stroke.special {
            press(keyCode: KeyCodes.code(for: special), flags: flags)
        } else if let character = stroke.character?.lowercased(), let code = KeyCodes.code(forCharacter: character) {
            press(keyCode: code, flags: flags)
        } else if let character = stroke.character {
            typeUnicode(character)
        }
    }

    /// Presses a key like a real keyboard: modifier keys go down first and come back up after,
    /// so the system never thinks a modifier is still held.
    func press(keyCode: CGKeyCode, flags: CGEventFlags) {
        let modifiers = Self.modifierKeys.filter { flags.contains($0.flag) }
        var held: CGEventFlags = []
        for modifier in modifiers {
            held.insert(modifier.flag)
            postModifier(modifier.code, flags: held)
        }
        var keyFlags = held
        if KeyCodes.isArrow(keyCode) {
            keyFlags.formUnion([.maskSecondaryFn, .maskNumericPad])
        }
        for isDown in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown) else { continue }
            event.flags = keyFlags
            event.post(tap: .cghidEventTap)
        }
        for modifier in modifiers.reversed() {
            held.remove(modifier.flag)
            postModifier(modifier.code, flags: held)
        }
    }

    private static let modifierKeys: [(flag: CGEventFlags, code: CGKeyCode)] = [
        (.maskControl, 59),
        (.maskAlternate, 58),
        (.maskShift, 56),
        (.maskCommand, 55),
    ]

    private func postModifier(_ code: CGKeyCode, flags: CGEventFlags) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true) else { return }
        event.type = .flagsChanged
        event.flags = flags
        event.post(tap: .cghidEventTap)
    }

    /// Releases every modifier, in case an earlier event left one "held" system-wide.
    func releaseAllModifiers() {
        for modifier in Self.modifierKeys {
            postModifier(modifier.code, flags: [])
        }
    }

    private static func flags(for modifiers: [KeyModifier]) -> CGEventFlags {
        var flags: CGEventFlags = []
        for modifier in modifiers {
            switch modifier {
            case .command: flags.insert(.maskCommand)
            case .option: flags.insert(.maskAlternate)
            case .control: flags.insert(.maskControl)
            case .shift: flags.insert(.maskShift)
            }
        }
        return flags
    }

    // MARK: - Gestures

    func perform(_ gesture: TrackpadGesture) {
        switch gesture {
        case .missionControl:
            // Exactly what the three-finger swipe up does on a real trackpad.
            if !dockNotification("com.apple.expose.awake") {
                press(keyCode: KeyCodes.up, flags: .maskControl)
            }
        case .appExpose:
            if !dockNotification("com.apple.expose.front.awake") {
                press(keyCode: KeyCodes.down, flags: .maskControl)
            }
        case .showDesktop:
            if !dockNotification("com.apple.showdesktop.awake") {
                runMissionControl(argument: "1")
            }
        case .spaceLeft:
            press(keyCode: KeyCodes.left, flags: .maskControl)
        case .spaceRight:
            press(keyCode: KeyCodes.right, flags: .maskControl)
        case .launchpad:
            if !dockNotification("com.apple.launchpad.toggle") {
                for path in ["/System/Applications/Launchpad.app", "/System/Applications/Apps.app"]
                where FileManager.default.fileExists(atPath: path) {
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                    break
                }
            }
        case .back:
            press(keyCode: KeyCodes.leftBracket, flags: .maskCommand)
        case .forward:
            press(keyCode: KeyCodes.rightBracket, flags: .maskCommand)
        case .zoomIn:
            press(keyCode: KeyCodes.equal, flags: .maskCommand)
        case .zoomOut:
            press(keyCode: KeyCodes.minus, flags: .maskCommand)
        case .lookUp:
            press(keyCode: KeyCodes.code(forCharacter: "d") ?? 2, flags: [.maskControl, .maskCommand])
        }
    }

    private typealias CoreDockSendNotification = @convention(c) (CFString, Int32) -> Void

    /// Asks the Dock directly (same mechanism the trackpad gestures use).
    private func dockNotification(_ name: String) -> Bool {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/Frameworks/HIServices.framework/HIServices", RTLD_LAZY),
              let symbol = dlsym(handle, "CoreDockSendNotification") else { return false }
        unsafeBitCast(symbol, to: CoreDockSendNotification.self)(name as CFString, 0)
        return true
    }

    private func runMissionControl(argument: String?) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control")
        process.arguments = argument.map { [$0] } ?? []
        try? process.run()
    }
}

/// Virtual key codes for the ANSI layout (physical key positions).
enum KeyCodes {
    static let returnKey: CGKeyCode = 36
    static let tab: CGKeyCode = 48
    static let space: CGKeyCode = 49
    static let delete: CGKeyCode = 51
    static let escape: CGKeyCode = 53
    static let forwardDelete: CGKeyCode = 117
    static let home: CGKeyCode = 115
    static let end: CGKeyCode = 119
    static let pageUp: CGKeyCode = 116
    static let pageDown: CGKeyCode = 121
    static let left: CGKeyCode = 123
    static let right: CGKeyCode = 124
    static let down: CGKeyCode = 125
    static let up: CGKeyCode = 126
    static let leftBracket: CGKeyCode = 33
    static let rightBracket: CGKeyCode = 30
    static let equal: CGKeyCode = 24
    static let minus: CGKeyCode = 27

    static func isArrow(_ code: CGKeyCode) -> Bool {
        (123...126).contains(code)
    }

    static func code(for key: SpecialKey) -> CGKeyCode {
        switch key {
        case .returnKey: return returnKey
        case .tab: return tab
        case .space: return space
        case .delete: return delete
        case .forwardDelete: return forwardDelete
        case .escape: return escape
        case .left: return left
        case .right: return right
        case .up: return up
        case .down: return down
        case .home: return home
        case .end: return end
        case .pageUp: return pageUp
        case .pageDown: return pageDown
        }
    }

    private static let characters: [String: CGKeyCode] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9,
        "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17,
        "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35,
        "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, "\\": 42, ",": 43, "/": 44, "n": 45,
        "m": 46, ".": 47, "`": 50, " ": 49,
    ]

    static func code(forCharacter character: String) -> CGKeyCode? {
        characters[character]
    }
}
