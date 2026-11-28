import Foundation

enum NetworkInfo {
    /// IPv4 addresses of active, non-loopback interfaces (Wi-Fi, Ethernet, Tailscale…).
    static func addresses() -> [String] {
        var result: [String] = []
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }

        for entry in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(entry.pointee.ifa_flags)
            guard let address = entry.pointee.ifa_addr,
                  address.pointee.sa_family == UInt8(AF_INET),
                  flags & IFF_UP != 0,
                  flags & IFF_LOOPBACK == 0 else { continue }

            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let status = getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
            guard status == 0 else { continue }
            let text = String(cString: host)
            if !result.contains(text) {
                result.append(text)
            }
        }
        // Tailscale first so it's easy to spot.
        return result.sorted { isTailscaleAddress($0) && !isTailscaleAddress($1) }
    }
}
