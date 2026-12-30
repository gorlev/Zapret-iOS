import Darwin
import Foundation
import Network

/// Calls `onMove` when the iPhone moves to another network, such as from Wi-Fi
/// to cellular: UDP sockets opened on the old network can stay stuck to it.
/// Calls `onIPv6` when the internet over IPv6 comes or goes.
final class NetworkMoves: Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "network-moves")

    init() { monitor.start(queue: queue) }

    /// Whether the network has IPv6 now, waiting up to a second for a network.
    /// True when there is none yet: `follow` corrects it.
    func hasIPv6() async -> Bool {
        for _ in 0..<10 {
            if let network = Self.network(on: monitor.currentPath), !network.addresses.isEmpty { return network.hasIPv6 }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return true
    }

    func follow(hasIPv6: Bool, onMove: @escaping @Sendable () -> Void, onIPv6: @escaping @Sendable (Bool) -> Void) {
        nonisolated(unsafe) var last: NetworkIdentity? // both only used on the monitor's queue
        nonisolated(unsafe) var hasIPv6 = hasIPv6
        let look: @Sendable (NWPath) -> Void = { path in
            guard let current = Self.network(on: path) else { return }
            let name = current.interface
            if let last, !last.isSameNetwork(as: current) {
                TunnelLog.write("The network changed (\(last.interface) to \(name)).")
                onMove()
            }
            if !current.addresses.isEmpty, current.hasIPv6 != hasIPv6 {
                hasIPv6 = current.hasIPv6
                onIPv6(hasIPv6)
            }
            // Between two networks there may be no address yet: compare with the last real one.
            if last?.interface != name || !current.addresses.isEmpty { last = current }
        }
        queue.async { [monitor] in
            monitor.pathUpdateHandler = look
            look(monitor.currentPath)
        }
    }

    private static func network(on path: NWPath) -> NetworkIdentity? {
        // The tunnel itself is one of the interfaces (utun, type "other").
        guard path.status == .satisfied,
              let name = path.availableInterfaces.first(where: { $0.type != .other && $0.type != .loopback })?.name
        else { return nil }
        return .current(interface: name)
    }

    deinit { monitor.cancel() }
}

/// What tells one network from another. Path updates also come for small things,
/// and new sockets in the middle of a call can end it, so only a real move counts.
struct NetworkIdentity: Equatable {
    var interface: String
    /// IPv4 addresses, and the first half of IPv6 ones (the rest changes daily).
    var addresses: Set<[UInt8]>

    /// An address for the internet over IPv6 (2000::/3). Private ones, which a
    /// router can give without any IPv6 internet, do not count.
    var hasIPv6: Bool { addresses.contains { $0.count == 8 && $0[0] & 0xe0 == 0x20 } }

    /// The same interface, and at least one address stayed. An address that comes
    /// late (IPv6 often does) is not a move.
    func isSameNetwork(as other: NetworkIdentity) -> Bool {
        interface == other.interface
            && (addresses.isEmpty || other.addresses.isEmpty || !addresses.isDisjoint(with: other.addresses))
    }

    static func current(interface: String) -> NetworkIdentity {
        var found = NetworkIdentity(interface: interface, addresses: [])
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return found }
        defer { freeifaddrs(first) }
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let sa = pointer.pointee.ifa_addr, String(cString: pointer.pointee.ifa_name) == interface else { continue }
            switch Int32(sa.pointee.sa_family) {
            case AF_INET:
                let bytes = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin_addr) { Array($0) }
                }
                found.insert(bytes)
            case AF_INET6:
                let bytes = sa.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) }
                }
                found.insert(bytes)
            default: break
            }
        }
        return found
    }

    /// Leaves out addresses that every network has: link-local ones, and
    /// 192.0.0.x, which iOS uses for IPv4 on IPv6-only cellular networks.
    mutating func insert(_ address: [UInt8]) {
        if address.count == 4 {
            if address.starts(with: [169, 254]) || address.starts(with: [192, 0, 0]) { return }
            addresses.insert(address)
        } else {
            if address[0] == 0xfe && address[1] & 0xc0 == 0x80 { return }
            addresses.insert(Array(address.prefix(8)))
        }
    }
}
