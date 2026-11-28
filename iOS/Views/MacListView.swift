import SwiftUI

struct MacListView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var showingAdd = false

    var body: some View {
        MacListContent(browser: connection.browser, showingAdd: $showingAdd)
            .sheet(isPresented: $showingAdd) {
                AddMacView()
                    .environmentObject(connection)
            }
    }
}

private struct MacListContent: View {
    @EnvironmentObject private var connection: ConnectionManager
    @ObservedObject var browser: MacBrowser
    @Binding var showingAdd: Bool

    private var nearbyUnsaved: [MacBrowser.Found] {
        browser.found.filter { found in
            !connection.savedMacs.contains { $0.id == found.serverID }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                header

                if !connection.savedMacs.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Engraved("My Macs")
                        ForEach(connection.savedMacs) { mac in
                            MacKey(
                                name: mac.name,
                                detail: detail(for: mac),
                                isNearby: browser.endpoint(for: mac.id) != nil
                            ) {
                                connection.select(mac)
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    connection.forget(mac)
                                } label: {
                                    Label("Forget", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .metalPlate()
                }

                VStack(alignment: .leading, spacing: 12) {
                    Engraved("Nearby")
                    if nearbyUnsaved.isEmpty {
                        HStack(spacing: 10) {
                            ProgressView().tint(HW.orange)
                            Text("Looking for Macs on this Wi-Fi…")
                                .textCase(.uppercase)
                                .lcdText(size: 11)
                        }
                        .lcdScreen()
                    } else {
                        ForEach(nearbyUnsaved) { found in
                            MacKey(name: found.name, detail: String(localized: "Tap to pair"), isNearby: true) {
                                connection.select(found)
                            }
                        }
                    }
                    Text("Open MacRemoteHelper on your Mac and keep both devices on the same Wi-Fi. To control your Mac from anywhere, install Tailscale on both devices and pair once at home.")
                        .font(.footnote)
                        .foregroundStyle(HW.inkDim)
                }
                .metalPlate()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: "MACREMOTE")
                    .lcdText(size: 22, weight: .bold)
                Text("Choose a Mac to control")
                    .textCase(.uppercase)
                    .lcdText(size: 10, color: HW.orange.opacity(0.6))
            }
            Spacer()
            Button {
                showingAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 46, height: 46)
            }
            .buttonStyle(MetalKeyStyle(shape: .circle))
            .accessibilityLabel(Text("Add Mac manually"))
        }
        .lcdScreen(padding: 16)
        .padding(.top, 6)
    }

    private func detail(for mac: SavedMac) -> String {
        if browser.endpoint(for: mac.id) != nil {
            return String(localized: "On this Wi-Fi")
        }
        if mac.remoteHost != nil {
            return String(localized: "Remote via Tailscale")
        }
        return String(localized: "Not nearby")
    }
}

private struct MacKey: View {
    let name: String
    let detail: String
    let isNearby: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: name)
                        .font(.system(size: 16, weight: .semibold))
                    Engraved(LocalizedStringKey(detail), size: 8.5)
                }
                Spacer()
                LED(isOn: isNearby, color: HW.green, size: 7)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(HW.inkFaint)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 66)
        }
        .buttonStyle(MetalKeyStyle(shape: .rounded(18)))
    }
}
