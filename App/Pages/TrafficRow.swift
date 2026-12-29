import NetworkExtension
import SwiftUI

/// Downloaded and uploaded since the bypass started. Asks the tunnel every two
/// seconds, only while this is on screen, the app is in front, and the bypass is on.
struct TrafficRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var traffic: Traffic?

    var body: some View {
        AdaptiveRow(spacing: Space.md) {
            StatTile(title: "Downloaded", symbol: "arrow.down", value: text(traffic?.downloaded))
            StatTile(title: "Uploaded", symbol: "arrow.up", value: text(traffic?.uploaded))
        }
        .fixedSize(horizontal: false, vertical: true)
        .task(id: model.state == .running && scenePhase == .active) { await poll() }
    }

    private func text(_ bytes: Int64?) -> String {
        bytes?.formatted(.byteCount(style: .file, spellsOutZero: false)) ?? "—"
    }

    private func poll() async {
        guard model.state == .running else {
            traffic = nil
            return
        }
        #if DEBUG
        // Sample numbers for screenshots: there is no tunnel in the simulator.
        if ProcessInfo.processInfo.environment["ZAPRET_DEMO"] == "on" {
            traffic = Traffic(downloaded: 48_700_000, uploaded: 3_200_000)
            return
        }
        #endif
        guard scenePhase == .active,
              let session = await BypassControl.loadManager()?.connection as? NETunnelProviderSession else { return }
        while !Task.isCancelled {
            // The answer comes on another thread; no answer just leaves the last numbers.
            try? session.sendProviderMessage(Data([0])) { @Sendable reply in
                guard let new = reply.flatMap(Traffic.init(reply:)) else { return }
                Task { @MainActor in
                    if model.state == .running { traffic = new }
                }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }
}
