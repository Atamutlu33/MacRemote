import SwiftUI

struct AddMacView: View {
    @EnvironmentObject private var connection: ConnectionManager
    @Environment(\.dismiss) private var dismiss
    @State private var host = ""
    @State private var port = String(RemoteProtocol.defaultPort)

    private var portValue: UInt16? { UInt16(port) }
    private var canConnect: Bool {
        !host.trimmingCharacters(in: .whitespaces).isEmpty && portValue != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Address", text: $host, prompt: Text(verbatim: "100.101.102.103"))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                } footer: {
                    Text("Use your Mac's Tailscale name or 100.x.x.x address – the MacRemote menu on your Mac shows it. Tailscale must be running on both devices.")
                }
            }
            .scrollContentBackground(.hidden)
            .background { UI.background.ignoresSafeArea() }
            .navigationTitle("Add Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") {
                        guard let portValue else { return }
                        connection.connectManually(host: host, port: portValue)
                        dismiss()
                    }
                    .disabled(!canConnect)
                }
            }
        }
    }
}
