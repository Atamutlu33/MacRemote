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
            VStack(alignment: .leading, spacing: 22) {
                header

                if !connection.savedMacs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionLabel(text: "My Macs")
                        VStack(spacing: 0) {
                            ForEach(Array(connection.savedMacs.enumerated()), id: \.element.id) { index, mac in
                                if index > 0 { Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 66) }
                                MacRow(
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
                        .background(UI.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionLabel(text: "Nearby")
                    VStack(spacing: 0) {
                        if nearbyUnsaved.isEmpty {
                            HStack(spacing: 12) {
                                ProgressView().tint(.white)
                                Text("Looking for Macs on this Wi-Fi…")
                                    .font(.system(size: 15))
                                    .foregroundStyle(UI.secondary)
                                Spacer()
                            }
                            .padding(16)
                        } else {
                            ForEach(Array(nearbyUnsaved.enumerated()), id: \.element.id) { index, found in
                                if index > 0 { Divider().overlay(Color.white.opacity(0.06)).padding(.leading, 66) }
                                MacRow(name: found.name, detail: String(localized: "Tap to pair"), isNearby: true) {
                                    connection.select(found)
                                }
                            }
                        }
                    }
                    .background(UI.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    Text("Open MacRemoteHelper on your Mac and keep both devices on the same Wi-Fi. To control your Mac from anywhere, install Tailscale on both devices and pair once at home.")
                        .font(.system(size: 13))
                        .foregroundStyle(UI.secondary)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Choose a Mac to control")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(UI.secondary)
                Text(verbatim: "MacRemote")
                    .font(.system(size: 32, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
            }
            Spacer()
            Button {
                showingAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(UI.card, in: Circle())
            }
            .buttonStyle(PressStyle(scale: 0.92))
            .accessibilityLabel(Text("Add Mac manually"))
        }
        .padding(.top, 8)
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

private struct SectionLabel: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(UI.secondary)
            .padding(.leading, 4)
    }
}

private struct MacRow: View {
    let name: String
    let detail: String
    let isNearby: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(UI.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isNearby ? UI.green : UI.secondary.opacity(0.6))
                            .frame(width: 6, height: 6)
                        Text(verbatim: detail)
                            .font(.system(size: 13))
                            .foregroundStyle(UI.secondary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.25))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.99))
    }
}
