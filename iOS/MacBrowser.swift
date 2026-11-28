import Foundation
import Network

/// Finds MacRemote helpers on the local network via Bonjour.
final class MacBrowser: ObservableObject {
    struct Found: Identifiable, Equatable {
        let name: String
        let serverID: String?
        let endpoint: NWEndpoint
        var id: String { serverID ?? name }
    }

    @Published private(set) var found: [Found] = []
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: RemoteProtocol.serviceType, domain: nil), using: parameters)

        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var unique: [String: Found] = [:]
            for result in results {
                guard case let .service(name, _, _, _) = result.endpoint else { continue }
                var serverID: String?
                if case let .bonjour(txt) = result.metadata {
                    serverID = txt["id"]
                }
                let item = Found(name: name, serverID: serverID, endpoint: result.endpoint)
                unique[item.id] = unique[item.id] ?? item
            }
            self?.found = unique.values.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed = state {
                self?.stop()
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { self?.start() }
            }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
        found = []
    }

    func endpoint(for serverID: String) -> NWEndpoint? {
        found.first { $0.serverID == serverID }?.endpoint
    }
}
