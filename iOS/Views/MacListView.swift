import SwiftUI

struct MacListView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @State private var showingAdd = false

    var body: some View {
        MacListContent(browser: connection.browser)
            .navigationTitle("Macs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(Text("Add Mac manually"))
                }
            }
            .sheet(isPresented: $showingAdd) {
                AddMacView()
                    .environmentObject(connection)
            }
    }
}

private struct MacListContent: View {
    @EnvironmentObject private var connection: ConnectionManager
    @ObservedObject var browser: MacBrowser

    private var nearbyUnsaved: [MacBrowser.Found] {
        browser.found.filter { found in
            !connection.savedMacs.contains { $0.id == found.serverID }
        }
    }

    var body: some View {
        List {
            if !connection.savedMacs.isEmpty {
                Section("My Macs") {
                    ForEach(connection.savedMacs) { mac in
                        Button {
                            connection.select(mac)
                        } label: {
                            MacRow(
                                name: mac.name,
                                detail: detail(for: mac),
                                isNearby: browser.endpoint(for: mac.id) != nil
                            )
                        }
                        .swipeActions {
                            Button(role: .destructive) {
                                connection.forget(mac)
                            } label: {
                                Label("Forget", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section {
                if nearbyUnsaved.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking for Macs on this Wi-Fi…")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(nearbyUnsaved) { found in
                        Button {
                            connection.select(found)
                        } label: {
                            MacRow(name: found.name, detail: String(localized: "Tap to pair"), isNearby: true)
                        }
                    }
                }
            } header: {
                Text("Nearby")
            } footer: {
                Text("Open MacRemoteHelper on your Mac and keep both devices on the same Wi-Fi. To control your Mac from anywhere, install Tailscale on both devices and pair once at home.")
            }
        }
        .listStyle(.insetGrouped)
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

private struct MacRow: View {
    let name: String
    let detail: String
    let isNearby: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "laptopcomputer")
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(verbatim: detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Circle()
                .fill(isNearby ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 8, height: 8)
        }
        .padding(.vertical, 4)
    }
}
