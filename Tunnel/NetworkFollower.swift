import Foundation
import Network

/// Picks the strategy for the network the phone is on, and notices when that
/// changes (rules in NetworkWatch). Everything after `choose` runs on `queue`.
final class NetworkFollower: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "network-follower")
    private var watch: NetworkWatch?
    private var timer: DispatchWorkItem?
    private var endTunnel: (@Sendable () -> Void)?

    deinit { monitor.cancel() }

    /// Puts the mobile data strategy in `config` when it applies. Returns the
    /// follower to `follow` with once the tunnel is up; nil when nothing can
    /// change, which includes Find a Strategy's tries.
    static func choose(for config: inout TunnelConfig) async -> NetworkFollower? {
        var run = TunnelRun.load()
        run.usesMobileStrategy = false
        run.needsRestart = false
        guard let mobile = config.cellularStrategy, mobile != config.strategy else {
            run.save()
            return nil
        }
        let follower = NetworkFollower()
        // Without internet yet, the last network is the best guess; `follow` corrects it.
        let kind = await follower.firstNetwork() ?? run.network ?? .wifi
        run.network = kind
        run.usesMobileStrategy = kind.usesMobileStrategy(mobile, insteadOf: config.strategy)
        run.save()
        if run.usesMobileStrategy { config.strategy = mobile }
        TunnelLog.write(run.usesMobileStrategy ? "On mobile data: using the mobile data strategy."
                                               : "On Wi-Fi: using the Wi-Fi strategy.")
        follower.watch = NetworkWatch(startedOn: kind)
        return follower
    }

    /// The network as soon as there is internet, waiting up to two seconds.
    private func firstNetwork() async -> NetworkKind? {
        monitor.start(queue: queue)
        for _ in 0..<20 {
            if let kind = Self.kind(of: monitor.currentPath) { return kind }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return nil
    }

    /// `endTunnel` ends this tunnel; iOS then starts it again with the other strategy.
    func follow(endTunnel: @escaping @Sendable () -> Void) {
        queue.async { [self] in
            self.endTunnel = endTunnel
            monitor.pathUpdateHandler = { [weak self] in self?.look(at: $0) }
            look(at: monitor.currentPath)
        }
    }

    private func look(at path: NWPath) {
        switch watch?.saw(Self.kind(of: path)) {
        case .startTimer:
            let timer = DispatchWorkItem { [weak self] in self?.settled() }
            self.timer = timer
            queue.asyncAfter(deadline: .now() + NetworkWatch.settleTime, execute: timer)
        case .stopTimer:
            timer?.cancel()
        case .fitsAgain:
            var run = TunnelRun.load()
            run.needsRestart = false
            run.save()
        case .nothing, nil:
            break
        }
    }

    private func settled() {
        // The phone may have slept in between: look once more.
        let path = monitor.currentPath
        look(at: path)
        let action = watch?.settled(iOSRestarts: SharedPrefs.keepOn) ?? .nothing
        guard action != .nothing, let kind = Self.kind(of: path) else { return }
        var run = TunnelRun.load()
        let network = kind == .mobile ? "mobile data" : "Wi-Fi"
        if action == .endTunnel {
            run.network = kind
            run.save()
            TunnelLog.write("Now on \(network): restarting with its strategy.")
            endTunnel?()
        } else {
            run.needsRestart = true
            run.save()
            TunnelLog.write("Now on \(network): its strategy starts when Zapret opens.")
        }
    }

    private static func kind(of path: NWPath) -> NetworkKind? {
        NetworkKind(isConnected: path.status == .satisfied, interfaces: path.availableInterfaces.map {
            switch $0.type {
            case .cellular: .cellular
            case .wifi: .wifi
            case .wiredEthernet: .wired
            default: .other
            }
        })
    }
}
