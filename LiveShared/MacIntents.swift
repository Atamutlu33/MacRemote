import AppIntents
import Foundation

// These intents are compiled into the app and the widget extension. As LiveActivityIntents they
// always run inside the app (woken in the background), which holds the connection to the Mac.

struct PlayPauseMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Play/Pause on Mac"
    static var description = IntentDescription("Plays or pauses music and video on your Mac.")
    static var isDiscoverable = true

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.playPause)
        return .result()
    }
}

struct NextTrackMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Next Track on Mac"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.next)
        return .result()
    }
}

struct PreviousTrackMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Previous Track on Mac"
    static var isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.previous)
        return .result()
    }
}

struct LockMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Lock Mac"
    static var description = IntentDescription("Locks your Mac's screen.")
    static var isDiscoverable = true

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.lock)
        return .result()
    }
}

struct VolumeUpMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Mac Volume Up"
    static var isDiscoverable = true

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.volumeUp)
        return .result()
    }
}

struct VolumeDownMacIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Mac Volume Down"
    static var isDiscoverable = true

    func perform() async throws -> some IntentResult {
        await MacIntentRunner.run(.volumeDown)
        return .result()
    }
}

enum MacIntentAction {
    case playPause, next, previous, lock, volumeUp, volumeDown
}

enum MacIntentRunner {
    static func run(_ action: MacIntentAction) async {
        #if !WIDGET_EXTENSION
        let command: Command
        switch action {
        case .playPause: command = .playPause
        case .next: command = .nextTrack
        case .previous: command = .previousTrack
        case .lock: command = .lock
        case .volumeUp: command = .changeVolume(6)
        case .volumeDown: command = .changeVolume(-6)
        }
        await ConnectionManager.shared.runInBackground(command)
        #endif
    }
}
