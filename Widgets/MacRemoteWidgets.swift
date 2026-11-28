import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

@main
struct MacRemoteWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingLiveActivity()
        LockMacControl()
        PlayPauseMacControl()
        VolumeUpMacControl()
        VolumeDownMacControl()
    }
}

// MARK: - Control Center

struct LockMacControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.atamutlu.MacRemote.lock") {
            ControlWidgetButton(action: LockMacIntent()) {
                Label("Lock Mac", systemImage: "lock.laptopcomputer")
            }
        }
        .displayName("Lock Mac")
        .description("Locks your Mac's screen.")
    }
}

struct PlayPauseMacControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.atamutlu.MacRemote.playpause") {
            ControlWidgetButton(action: PlayPauseMacIntent()) {
                Label("Play/Pause", systemImage: "playpause.fill")
            }
        }
        .displayName("Play/Pause on Mac")
        .description("Plays or pauses music and video on your Mac.")
    }
}

struct VolumeUpMacControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.atamutlu.MacRemote.volumeup") {
            ControlWidgetButton(action: VolumeUpMacIntent()) {
                Label("Mac Volume Up", systemImage: "speaker.plus.fill")
            }
        }
        .displayName("Mac Volume Up")
        .description("Turns your Mac's volume up.")
    }
}

struct VolumeDownMacControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.atamutlu.MacRemote.volumedown") {
            ControlWidgetButton(action: VolumeDownMacIntent()) {
                Label("Mac Volume Down", systemImage: "speaker.minus.fill")
            }
        }
        .displayName("Mac Volume Down")
        .description("Turns your Mac's volume down.")
    }
}

// MARK: - Live Activity

struct NowPlayingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in
            LockScreenView(context: context)
                .activityBackgroundTint(Color(white: 0.11).opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Cover(state: context.state, size: 52)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Equalizer(state: context.state, height: 18)
                        .padding(.trailing, 6)
                        .frame(maxHeight: .infinity)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: context.state.title)
                            .font(.system(size: 16, weight: .semibold))
                            .lineLimit(1)
                        Text(verbatim: context.state.subtitle)
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        MacLabel(name: context.attributes.macName, source: nil)
                        Spacer()
                        PlayerButtons(state: context.state, spacing: 30)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 4)
                }
            } compactLeading: {
                Cover(state: context.state, size: 23, radius: 6)
            } compactTrailing: {
                Equalizer(state: context.state, height: 14)
            } minimal: {
                Cover(state: context.state, size: 23, radius: 12)
            }
            .keylineTint(KindStyle(context.state.kind).color)
        }
    }
}

private struct LockScreenView: View {
    let context: ActivityViewContext<NowPlayingAttributes>

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Cover(state: context.state, size: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: context.state.title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(verbatim: context.state.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Equalizer(state: context.state, height: 16)
            }
            HStack {
                MacLabel(name: context.attributes.macName, source: context.state.source)
                Spacer()
                PlayerButtons(state: context.state, spacing: 28)
            }
        }
        .padding(16)
    }
}

private struct MacLabel: View {
    let name: String
    let source: String?

    var body: some View {
        Label {
            Text(verbatim: source.map { "\(name) · \($0)" } ?? name)
                .lineLimit(1)
        } icon: {
            Image(systemName: "laptopcomputer")
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white.opacity(0.6))
    }
}

private struct PlayerButtons: View {
    let state: NowPlayingAttributes.ContentState
    let spacing: CGFloat

    private var playSymbol: String {
        switch state.isPlaying {
        case true?: return "pause.fill"
        case false?: return "play.fill"
        case nil: return "playpause.fill"
        }
    }

    var body: some View {
        HStack(spacing: spacing) {
            Button(intent: PreviousTrackMacIntent()) {
                Image(systemName: "backward.fill").font(.system(size: 19))
            }
            Button(intent: PlayPauseMacIntent()) {
                Image(systemName: playSymbol).font(.system(size: 25))
            }
            Button(intent: NextTrackMacIntent()) {
                Image(systemName: "forward.fill").font(.system(size: 19))
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }
}

private struct KindStyle {
    let color: Color
    let symbol: String

    init(_ kind: String) {
        switch kind {
        case "youtube": color = Color(red: 1, green: 0, blue: 0.2); symbol = "play.rectangle.fill"
        case "netflix": color = Color(red: 0.9, green: 0.04, blue: 0.08); symbol = "n.square.fill"
        case "video": color = Color(red: 0.04, green: 0.52, blue: 1); symbol = "play.tv.fill"
        case "music": color = Color(red: 1, green: 0.33, blue: 0); symbol = "music.note"
        default: color = Color(red: 0.12, green: 0.84, blue: 0.38); symbol = "music.note"
        }
    }
}

private struct Cover: View {
    let state: NowPlayingAttributes.ContentState
    let size: CGFloat
    var radius: CGFloat?

    var body: some View {
        let style = KindStyle(state.kind)
        let shape = RoundedRectangle(cornerRadius: radius ?? size * 0.22, style: .continuous)
        Group {
            if let data = state.artwork, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if state.kind == "netflix" {
                Text(verbatim: "N")
                    .font(.system(size: size * 0.62, weight: .heavy))
                    .foregroundStyle(style.color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(white: 0.08))
            } else {
                Image(systemName: state.kind == "youtube" ? "play.fill" : style.symbol)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(style.color)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }
}

/// Four little bars in the app's colour; flat when paused.
private struct Equalizer: View {
    let state: NowPlayingAttributes.ContentState
    let height: CGFloat

    var body: some View {
        let color = KindStyle(state.kind).color
        let levels: [CGFloat] = state.isPlaying == false ? [0.25, 0.25, 0.25, 0.25] : [0.5, 0.9, 0.6, 1.0]
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(levels.indices, id: \.self) { index in
                Capsule()
                    .fill(color)
                    .frame(width: 3, height: height * levels[index])
            }
        }
        .frame(height: height, alignment: .bottom)
    }
}
