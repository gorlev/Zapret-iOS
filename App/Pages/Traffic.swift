import Foundation

/// The tunnel's byte counters. hev-socks5-tunnel counts from the tunnel
/// interface's side: "tx" is what it read from the apps, so their upload, and
/// "rx" is what it wrote back to them, so their download.
nonisolated struct Traffic: Equatable, Sendable {
    let downloaded: Int64
    let uploaded: Int64

    /// The extension's JSON answer (PacketTunnelProvider.handleAppMessage).
    init?(reply: Data) {
        guard let counts = try? JSONDecoder().decode([String: Int64].self, from: reply),
              let received = counts["rxBytes"], let sent = counts["txBytes"] else { return nil }
        downloaded = received
        uploaded = sent
    }

    init(downloaded: Int64, uploaded: Int64) {
        self.downloaded = downloaded
        self.uploaded = uploaded
    }
}
