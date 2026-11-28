import Foundation
import IOKit.ps

/// Reads battery, CPU and memory figures.
final class StatusSampler {
    private let host = mach_host_self()
    private var lastTicks: [UInt32]?
    private var lastSample = Date.distantPast
    private var lastCPU: Double = 0

    // MARK: CPU

    func cpuUsage() -> Double {
        guard Date().timeIntervalSince(lastSample) >= 1 else { return lastCPU }

        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return lastCPU }

        // user, system, idle, nice
        let ticks: [UInt32] = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3]
        defer {
            lastTicks = ticks
            lastSample = Date()
        }
        guard let previous = lastTicks else { return 0 }

        let deltas = zip(ticks, previous).map { Double($0 &- $1) }
        let total = deltas.reduce(0, +)
        guard total > 0 else { return lastCPU }
        lastCPU = (deltas[0] + deltas[1] + deltas[3]) / total
        return lastCPU
    }

    // MARK: Memory

    func memory() -> (used: UInt64, total: UInt64) {
        let total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, total) }

        let pageSize = UInt64(sysconf(_SC_PAGESIZE))
        let internalPages = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let appPages = internalPages > purgeable ? internalPages - purgeable : 0
        // Same idea as Activity Monitor's "Memory Used": app + wired + compressed.
        let used = (appPages + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * pageSize
        return (min(used, total), total)
    }

    // MARK: Battery

    func battery() -> BatteryInfo? {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return nil }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                  (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = description[kIOPSMaxCapacityKey] as? Int,
                  maximum > 0 else { continue }

            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let onAC = (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let minutes = description[kIOPSTimeToEmptyKey] as? Int
            return BatteryInfo(
                percent: min(100, current * 100 / maximum),
                isCharging: charging,
                onAC: onAC,
                minutesRemaining: (minutes ?? -1) > 0 && !onAC ? minutes : nil
            )
        }
        return nil
    }
}
