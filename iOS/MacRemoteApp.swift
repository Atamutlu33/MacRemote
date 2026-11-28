import SwiftUI

@main
struct MacRemoteApp: App {
    @StateObject private var connection = ConnectionManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(connection)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}

enum AppTab: Hashable {
    case remote, trackpad, keyboard, mac
}

struct RootView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            AppBackground()
            if connection.target == nil {
                MacListView()
                    .transition(.opacity)
            } else {
                MainTabView()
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
            connection.setActive(phase == .active)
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

struct MainTabView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var selection: AppTab = .remote

    var body: some View {
        TabView(selection: $selection) {
            Tab("Remote", systemImage: "appletvremote.gen4.fill", value: AppTab.remote) {
                RemoteTab()
                    .background { AppBackground() }
            }
            Tab("Trackpad", systemImage: "hand.point.up.left.fill", value: AppTab.trackpad) {
                TrackpadTab()
                    .background { AppBackground() }
            }
            Tab("Keyboard", systemImage: "keyboard.fill", value: AppTab.keyboard) {
                KeyboardTab()
                    .background { AppBackground() }
            }
            Tab("Mac", systemImage: "laptopcomputer", value: AppTab.mac) {
                MacTab()
                    .background { AppBackground() }
            }
        }
        .overlay(alignment: .top) { BannerView() }
        .animation(.spring(duration: 0.35), value: connection.banner)
    }
}
