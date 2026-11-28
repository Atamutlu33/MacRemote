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
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "My Macs", systemImage: "star.fill")
                        ForEach(connection.savedMacs) { mac in
                            MacCard(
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
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionTitle(title: "Nearby", systemImage: "wifi")
                    if nearbyUnsaved.isEmpty {
                        HStack(spacing: 12) {
                            ProgressView().tint(.white)
                            Text("Looking for Macs on this Wi-Fi…")
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        .glassPanel(cornerRadius: 24)
                    } else {
                        ForEach(nearbyUnsaved) { found in
                            MacCard(name: found.name, detail: String(localized: "Tap to pair"), isNearby: true) {
                                connection.select(found)
                            }
                        }
                    }
                    Text("Open MacRemoteHelper on your Mac and keep both devices on the same Wi-Fi. To control your Mac from anywhere, install Tailscale on both devices and pair once at home.")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.55))
                        .padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "MacRemote")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                Text("Choose a Mac to control")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            Button {
                showingAdd = true
            } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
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

private struct MacCard: View {
    let name: String
    let detail: String
    let isNearby: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: "laptopcomputer")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .glassEffect(.regular.tint(Theme.accent.opacity(0.5)), in: .circle)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: name)
                        .font(.headline)
                        .foregroundStyle(.white)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(isNearby ? Color.green : Color.white.opacity(0.35))
                            .frame(width: 7, height: 7)
                        Text(verbatim: detail)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white.opacity(0.4))
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
    }
}
