import AppKit
import ApplicationServices
import CoreGraphics

/// Performs the actual actions on the Mac.
final class SystemControl {
    struct Audio {
        var volume: Int?
        var muted: Bool
    }

    private var scriptCache: [String: NSAppleScript] = [:]

    // MARK: - Dispatch

    /// Runs a command and returns a notice for the iPhone, if there is something to tell.
    func perform(_ command: Command) -> Notice? {
        switch command {
        case .playPause:
            return mediaKey(Self.keyPlay, remoteCommand: 2)
        case .nextTrack:
            return mediaKey(Self.keyNext, remoteCommand: 4)
        case .previousTrack:
            return mediaKey(Self.keyPrevious, remoteCommand: 5)
        case .setVolume(let value):
            setVolume(value)
        case .changeVolume(let delta):
            if let current = audioState().volume {
                setVolume(current + delta)
            }
        case .toggleMute:
            runScript("set volume output muted (not (output muted of (get volume settings)))")
        case .setBrightness(let value):
            return setBrightness(value) ? nil : .brightnessUnavailable
        case .changeBrightness(let delta):
            guard let current = brightness() else { return .brightnessUnavailable }
            return setBrightness(current + delta) ? nil : .brightnessUnavailable
        case .sleep:
            later { self.pmset("sleepnow") }
            return .goingToSleep
        case .displayOff:
            later { self.pmset("displaysleepnow") }
            return .displayOff
        case .lock:
            later { self.lockScreen() }
            return .lockingScreen
        case .restart:
            return loginWindowEvent("rrst") ? .restarting : .actionFailed
        case .shutDown:
            return loginWindowEvent("rsdn") ? .shuttingDown : .actionFailed
        case .refresh:
            break
        default:
            break
        }
        return nil
    }

    private func later(_ work: @escaping () -> Void) {
        // Give the reply time to reach the iPhone before the Mac goes away.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    // MARK: - Accessibility

    var isAccessibilityGranted: Bool { AXIsProcessTrusted() }

    /// Removes stale Accessibility entries (e.g. from older builds with another signature)
    /// and asks again, so the switch in System Settings belongs to this exact app.
    func resetAccessibility() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        process.arguments = ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "com.atamutlu.MacRemoteHelper"]
        try? process.run()
        process.waitUntilExit()
        requestAccessibility()
    }

    func requestAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Media

    private static let keyPlay = 16 // NX_KEYTYPE_PLAY
    private static let keyNext = 17 // NX_KEYTYPE_NEXT
    private static let keyPrevious = 18 // NX_KEYTYPE_PREVIOUS

    private func mediaKey(_ key: Int, remoteCommand: UInt32) -> Notice? {
        if isAccessibilityGranted {
            postMediaKey(key)
            return nil
        }
        // Without Accessibility we can't post key events; try MediaRemote as a fallback.
        if let send = mediaRemoteSend {
            _ = send(remoteCommand, nil)
        }
        return .accessibilityNeeded
    }

    private func postMediaKey(_ key: Int) {
        for isDown in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: isDown ? 0xA00 : 0xB00)
            let data1 = (key << 16) | ((isDown ? 0xA : 0xB) << 8)
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private typealias MRSendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool

    private lazy var mediaRemoteSend: MRSendCommand? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY),
              let symbol = dlsym(handle, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(symbol, to: MRSendCommand.self)
    }()

    // MARK: - Volume

    func audioState() -> Audio {
        let source = """
        set s to get volume settings
        set v to output volume of s
        set m to output muted of s
        if v is missing value then set v to -1
        if m is missing value then set m to false
        return (v as text) & "|" & (m as text)
        """
        guard let text = runScript(source)?.stringValue else { return Audio(volume: nil, muted: false) }
        let parts = text.split(separator: "|")
        let volume = parts.first.flatMap { Int($0) }.flatMap { $0 >= 0 ? $0 : nil }
        let muted = parts.count > 1 && parts[1] == "true"
        return Audio(volume: volume, muted: muted)
    }

    private func setVolume(_ value: Int) {
        let clamped = min(max(value, 0), 100)
        var source = "set volume output volume \(clamped)"
        if clamped > 0 {
            source += "\nset volume output muted false"
        }
        runScript(source, cache: false)
    }

    @discardableResult
    private func runScript(_ source: String, cache: Bool = true) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = scriptCache[source] {
            script = cached
        } else {
            guard let created = NSAppleScript(source: source) else { return nil }
            if cache { scriptCache[source] = created }
            script = created
        }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        return error == nil ? result : nil
    }

    // MARK: - Brightness (built-in display)

    private typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (UInt32, Float) -> Int32

    private lazy var displayServices: (getter: GetBrightness, setter: SetBrightness)? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let getter = dlsym(handle, "DisplayServicesGetBrightness"),
              let setter = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return (unsafeBitCast(getter, to: GetBrightness.self), unsafeBitCast(setter, to: SetBrightness.self))
    }()

    private func builtInDisplay() -> CGDirectDisplayID? {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        let capacity = count
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(capacity))
        guard CGGetOnlineDisplayList(capacity, &displays, &count) == .success else { return nil }
        return displays.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    func brightness() -> Double? {
        guard let services = displayServices, let display = builtInDisplay() else { return nil }
        var value: Float = 0
        guard services.getter(display, &value) == 0 else { return nil }
        return Double(value)
    }

    private func setBrightness(_ value: Double) -> Bool {
        guard let services = displayServices, let display = builtInDisplay() else { return false }
        let clamped = Float(min(max(value, 0), 1))
        return services.setter(display, clamped) == 0
    }

    // MARK: - Power

    private func pmset(_ argument: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = [argument]
        try? process.run()
    }

    private typealias LockScreen = @convention(c) () -> Int32

    private func lockScreen() {
        if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
           let symbol = dlsym(handle, "SACLockScreenImmediate") {
            _ = unsafeBitCast(symbol, to: LockScreen.self)()
        } else {
            pmset("displaysleepnow")
        }
    }

    /// "rrst" = restart, "rsdn" = shut down. Falls back to System Events.
    private func loginWindowEvent(_ code: String) -> Bool {
        if runScript("tell application \"loginwindow\" to «event aevt\(code)»", cache: false) != nil {
            return true
        }
        let fallback = code == "rrst" ? "restart" : "shut down"
        return runScript("tell application \"System Events\" to \(fallback)", cache: false) != nil
    }
}
