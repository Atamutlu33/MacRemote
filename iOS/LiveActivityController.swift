import ActivityKit
import Foundation

/// Keeps one Live Activity in step with what the Mac is playing.
/// A free developer account can't push updates, so it refreshes whenever the app is talking to the Mac
/// (open, or woken by a button on the Live Activity / Control Center).
final class LiveActivityController {
    static let shared = LiveActivityController()

    private var activity: Activity<NowPlayingAttributes>?
    private var lastState: NowPlayingAttributes.ContentState?
    private var endWork: DispatchWorkItem?

    private init() {
        // Pick up an activity left over from an earlier launch.
        activity = Activity<NowPlayingAttributes>.activities.first
        lastState = activity?.content.state
    }

    /// Call on the main queue with every state from the Mac.
    func sync(_ nowPlaying: NowPlaying?, macName: String) {
        guard let nowPlaying else {
            // Nothing playing: end a little later, so a quick track change doesn't flicker.
            if activity != nil, endWork == nil {
                let work = DispatchWorkItem { [weak self] in self?.end() }
                endWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 15, execute: work)
            }
            return
        }
        endWork?.cancel()
        endWork = nil

        let state = NowPlayingAttributes.ContentState(
            title: nowPlaying.title,
            subtitle: nowPlaying.artist ?? nowPlaying.source,
            source: nowPlaying.source,
            kind: nowPlaying.kind.rawValue,
            isPlaying: nowPlaying.isPlaying,
            artwork: nowPlaying.artwork
        )
        guard state != lastState || activity == nil else { return }
        lastState = state
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(4 * 3600))

        if let activity, activity.activityState == .active, activity.attributes.macName == macName {
            Task { await activity.update(content) }
            return
        }
        if let old = activity {
            Task { await old.end(nil, dismissalPolicy: .immediate) }
            activity = nil
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Starting only works while the app is open; updates work from the background too.
        activity = try? Activity.request(attributes: NowPlayingAttributes(macName: macName), content: content, pushType: nil)
    }

    func end() {
        endWork?.cancel()
        endWork = nil
        lastState = nil
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
