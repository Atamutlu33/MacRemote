import SwiftUI

@main
struct MacRemoteApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var connection = ConnectionManager.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(connection)
                .preferredColorScheme(.dark)
                .tint(UI.blue)
        }
    }
}

enum AppTab: CaseIterable, Hashable {
    case remote, trackpad, keyboard, screen, mac

    var title: LocalizedStringKey {
        switch self {
        case .remote: return "Remote"
        case .trackpad: return "Trackpad"
        case .keyboard: return "Keyboard"
        case .screen: return "Screen"
        case .mac: return "Mac"
        }
    }

    var symbol: String {
        switch self {
        case .remote: return "appletvremote.gen4"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .keyboard: return "keyboard"
        case .screen: return "play.display"
        case .mac: return "laptopcomputer"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            UI.background.ignoresSafeArea()
            if connection.target == nil {
                MacListView()
                    .transition(.opacity)
            } else {
                MainView()
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.35), value: connection.target == nil)
        .sheet(isPresented: pairingSheet) {
            PairingView()
                .environmentObject(connection)
                .interactiveDismissDisabled(connection.phase == .pairing)
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Only a real trip to the background closes the connection. The Face ID prompt makes the
            // app briefly "inactive"; dropping the link then lost the signed unlock request.
            connection.setActive(phase != .background)
        }
    }

    private var pairingSheet: Binding<Bool> {
        Binding(
            get: { connection.isPairingFlow },
            set: { presented in
                if !presented && connection.isPairingFlow {
                    connection.cancelPairing()
                }
            }
        )
    }
}

/// The four screens with a floating tab bar at the bottom.
struct MainView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var selection: AppTab = .remote
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    /// The Screen tab turned sideways: full screen, no tab bar.
    private var isFullScreen: Bool { selection == .screen && verticalSizeClass == .compact }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selection {
                case .remote: RemoteTab()
                case .trackpad: TrackpadTab()
                case .keyboard: KeyboardTab()
                case .screen: ScreenTab(feed: connection.screenFeed)
                case .mac: MacTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !isFullScreen {
                FloatingTabBar(selection: $selection)
                    .ignoresSafeArea(.keyboard)
            }
        }
        .overlay(alignment: .top) { BannerView() }
        .animation(.spring(duration: 0.35), value: connection.banner)
    }
}
