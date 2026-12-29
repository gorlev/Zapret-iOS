import Foundation
import Network
import UserNotifications

/// Runs the strategy watch while the bypass is on: `StrategyWatch` decides, this
/// opens the sites, keeps the record for the app, and posts the notification.
actor StrategyWatcher {
    private var machine = StrategyWatch(record: .load())
    private let probe: WatchProbe
    private let strategy: String
    private let monitor = NWPathMonitor()
    /// The network the last check plan was made for; nil until the first path.
    private var network: String?
    private var settling: Task<Void, Never>?
    private var timer: Task<Void, Never>?
    private var step: Task<Void, Never>?
    /// Bumped on every step, so a stopped one never answers.
    private var run = 0

    init(config: TunnelConfig) {
        probe = WatchProbe(socksPort: TunnelConfig.socksPort, dns: config.dns)
        strategy = config.strategy.joined(separator: " ")
    }

    func start() {
        perform(machine.started(strategy: strategy, isEnabled: WatchSettings.load().isEnabled, at: .now))
        monitor.pathUpdateHandler = { [weak self] path in
            // The interface and its routers tell networks apart; the tunnel itself is not one.
            let name = path.availableInterfaces.first { !$0.name.hasPrefix("utun") }?.name ?? ""
            let routers = path.gateways.map { "\($0)" }.sorted()
            let network = path.status == .satisfied ? ([name] + routers).joined(separator: " ") : ""
            Task { await self?.pathChanged(to: network) }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    /// The app changed the switch or the typed sites.
    func settingsChanged() {
        perform(machine.settingsChanged(isEnabled: WatchSettings.load().isEnabled, at: .now))
    }

    /// A path changes several times while a network comes up: wait until it rests.
    private func pathChanged(to name: String) {
        settling?.cancel()
        settling = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled, name != network else { return }
            let isFirst = network == nil
            network = name
            // The first path is the network the bypass started on.
            if isFirst, !name.isEmpty { return }
            perform(machine.networkChanged(isOnline: !name.isEmpty, at: .now))
        }
    }

    private func tick() {
        let settings = WatchSettings.load()
        let actions = settings.opened.flatMap { machine.siteOpened($0.host, at: $0.date) }
        perform(actions + machine.tick(sites: settings.sites, at: .now))
    }

    // MARK: - Carrying it out

    private func perform(_ actions: [StrategyWatch.Action]) {
        let probe = probe
        for action in actions {
            switch action {
            case .check(let hosts):
                begin {
                    let results = await Self.open(hosts, with: probe)
                    return { $0.checked(results, at: .now) }
                }
            case .confirm(let hosts):
                begin {
                    async let isOnline = WatchProbe.isOnline()
                    let results = await Self.open(hosts, with: probe)
                    let online = await isOnline
                    return { $0.confirmed(results, isOnline: online, at: .now) }
                }
            case .cancel: cancel()
            case .notify(let hosts):
                TunnelLog.write("Strategy watch: \(hosts.joined(separator: ", ")) stopped opening.")
                Self.notify(hosts)
            case .withdraw:
                UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [WatchNotice.id])
            }
        }
        machine.record.save()
        schedule()
    }

    /// Runs one step beside everything else, then gives its result to the machine.
    private func begin(_ work: @escaping @Sendable () async -> @Sendable (inout StrategyWatch) -> [StrategyWatch.Action]) {
        cancel()
        let current = run
        step = Task {
            let finish = await work()
            guard !Task.isCancelled, run == current else { return }
            perform(finish(&machine))
        }
    }

    private func cancel() {
        run += 1
        step?.cancel()
        step = nil
    }

    private func schedule() {
        timer?.cancel()
        timer = nil
        guard let next = machine.nextWake else { return }
        let wait = max(0, next.timeIntervalSinceNow)
        timer = Task {
            // A long wait may run late, so iOS can join it with other work.
            try? await Task.sleep(for: .seconds(wait), tolerance: .seconds(wait / 6))
            guard !Task.isCancelled else { return }
            tick()
        }
    }

    private static func open(_ hosts: [String], with probe: WatchProbe) async -> [String: Bool] {
        await withTaskGroup(of: (String, Bool?).self) { group in
            for host in hosts { group.addTask { (host, await probe.open(host)) } }
            var results: [String: Bool] = [:]
            for await (host, opened) in group { results[host] = opened }
            return results
        }
    }

    private static func notify(_ hosts: [String]) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your strategy stopped working")
        content.body = String(localized: "Zapret could not open \(hosts.formatted(.list(type: .and))) through the bypass. Tap to find a strategy that works.")
        content.sound = .default
        content.userInfo = [WatchNotice.sitesKey: hosts]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: WatchNotice.id, content: content, trigger: nil))
    }
}
