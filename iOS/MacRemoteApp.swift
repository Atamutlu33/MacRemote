import SwiftUI

@main
struct MacRemoteApp: App {
    @StateObject private var connection = ConnectionManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(connection)
                .preferredColorScheme(.dark)
                .tint(HW.orange)
        }
    }
}

enum AppTab: CaseIterable, Hashable {
    case remote, trackpad, keyboard, mac

    var title: LocalizedStringKey {
        switch self {
        case .remote: return "Remote"
        case .trackpad: return "Trackpad"
        case .keyboard: return "Keyboard"
        case .mac: return "Mac"
        }
    }

    var symbol: String {
        switch self {
        case .remote: return "dial.medium"
        case .trackpad: return "hand.point.up.left"
        case .keyboard: return "keyboard"
        case .mac: return "laptopcomputer"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            HardwareBackground()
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

/// The four screens with a metal mode selector at the bottom.
struct MainView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var selection: AppTab = .remote

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selection {
                case .remote: RemoteTab()
                case .trackpad: TrackpadTab()
                case .keyboard: KeyboardTab()
                case .mac: MacTab()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            ModeSelector(selection: $selection)
                .ignoresSafeArea(.keyboard)
        }
        .overlay(alignment: .top) { BannerView() }
        .animation(.spring(duration: 0.35), value: connection.banner)
    }
}

/// Bottom "mode dial": four metal keys with an LED over the active one.
struct ModeSelector: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 8) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    VStack(spacing: 5) {
                        LED(isOn: selection == tab, size: 5)
                        Image(systemName: tab.symbol)
                            .font(.system(size: 17, weight: .semibold))
                        Engraved(tab.title, size: 7.5, color: selection == tab ? HW.ink : HW.inkDim)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                }
                .buttonStyle(MetalKeyStyle(shape: .rounded(15), lit: selection == tab))
            }
        }
        .padding(8)
        .background {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            ZStack {
                shape.fill(Color.black.opacity(0.55))
                shape.strokeBorder(
                    LinearGradient(colors: [Color.black.opacity(0.8), Color.white.opacity(0.16)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            }
            .shadow(color: .black.opacity(0.6), radius: 18, y: 8)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 4)
    }
}
