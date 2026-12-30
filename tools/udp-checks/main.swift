// Checks when a network change gives UDP new sockets (Tunnel/NetworkMoves.swift),
// and that older saved settings allow UDP. Run by tools/check-udp.sh.
import Foundation

enum TunnelLog { static func write(_ line: String) {} }

nonisolated(unsafe) var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok  " : "FAIL", what)
    if !ok { failures += 1 }
}
func network(_ interface: String, _ addresses: [UInt8]...) -> NetworkIdentity {
    var out = NetworkIdentity(interface: interface, addresses: [])
    for address in addresses { out.insert(address) }
    return out
}
func ipv6(network: UInt8, host: UInt8) -> [UInt8] {
    [0x20, 1, 0xd, 0xb8, 0, 0, 0, network] + [UInt8](repeating: host, count: 8)
}

let home: [UInt8] = [192, 168, 1, 5], cafe: [UInt8] = [10, 0, 0, 5]
let linkLocal: [UInt8] = [0xfe, 0x80] + [UInt8](repeating: 1, count: 14)
check(network("en0", home).isSameNetwork(as: network("en0", home, ipv6(network: 1, host: 1))),
      "an IPv6 address that comes late keeps the sockets")
check(network("en0", ipv6(network: 1, host: 1)).isSameNetwork(as: network("en0", ipv6(network: 1, host: 2))),
      "a new temporary IPv6 address keeps the sockets")
check(!network("en0", home, linkLocal).isSameNetwork(as: network("en0", cafe, linkLocal)), "another Wi-Fi network is a change")
check(!network("en0", home).isSameNetwork(as: network("pdp_ip0", home)), "Wi-Fi to cellular is a change")
check(!network("pdp_ip0", [192, 0, 0, 2], ipv6(network: 1, host: 1))
    .isSameNetwork(as: network("pdp_ip0", [192, 0, 0, 2], ipv6(network: 9, host: 1))), "a new cellular address is a change")

check(network("en0", home, ipv6(network: 1, host: 1)).hasIPv6, "a public IPv6 address: the tunnel offers IPv6")
check(!network("en0", home, linkLocal).hasIPv6, "only a link-local address: no IPv6, so apps use IPv4")
check(!network("en0", home, [0xfd, 1] + [UInt8](repeating: 1, count: 14)).hasIPv6, "a private IPv6 address is not the internet")
check(network("pdp_ip0", [192, 0, 0, 2], ipv6(network: 1, host: 1)).hasIPv6, "an IPv6-only mobile network has IPv6")

let saved = #"{"strategy":[],"scope":"allSites","dns":"cloudflare","hasHostlist":false,"hasExcludes":false"#
let older = try JSONDecoder().decode(TunnelConfig.self, from: Data((saved + "}").utf8))
let off = try JSONDecoder().decode(TunnelConfig.self, from: Data((saved + #","allowUDP":false}"#).utf8))
check(older.allowUDP && !off.allowUDP, "older settings allow UDP, off stays off")
exit(failures == 0 ? 0 : 1)
