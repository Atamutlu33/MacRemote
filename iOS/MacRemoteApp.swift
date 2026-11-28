import SwiftUI

@main
struct MacRemoteApp: App {
    @StateObject private var connection = ConnectionManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(connection)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            if connection.target == nil {
                MacListView()
            } else {
                RemoteView()
            }
        }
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
