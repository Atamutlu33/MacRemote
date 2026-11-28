import ActivityKit
import Foundation

/// The Live Activity (lock screen + Dynamic Island) that shows what the Mac is playing.
struct NowPlayingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        /// Artist, or the app name for browser tabs.
        var subtitle: String
        /// "Spotify", "Chrome", …
        var source: String
        /// MediaKind raw value: spotify, youtube, netflix, video, music.
        var kind: String
        /// nil when the Mac can't tell (browser tabs).
        var isPlaying: Bool?
        /// Tiny JPEG cover.
        var artwork: Data?
    }

    var macName: String
}
