import Darwin
import Foundation
import Network

/// The last site check and strategy scan, for a problem report. Only in memory:
/// they are gone when the app quits.
enum RecentResults {
    private(set) static var check: ProblemReport.Check?
    private(set) static var scan: ProblemReport.Scan?
    /// The scan's sites, so that the report can take them out.
    private(set) static var scanSites: [String] = []

    static func remember(_ result: SiteCheck.Result, address: String, throughBypass: Bool) {
        let verdict = switch result.verdict {
        case .opened: "opened"
        case .siteError: "answered with an error"
        case .blocked: "did not open"
        }
        check = .init(address: address, verdict: verdict, text: result.text, throughBypass: throughBypass, date: .now)
    }

    static func remember(_ finder: StrategyFinder) {
        scanSites = finder.sites
        scan = .init(depth: finder.depth.rawValue, end: finder.phase == .finished ? "finished" : "stopped",
                     sites: finder.sites.count, tried: finder.finishedCount, planned: finder.trials.count,
                     blocks: finder.diagnoses.map(\.kind.rawValue),
                     working: finder.ranked.compactMap { trial in
                         guard case .works(let ms) = trial.status else { return nil }
                         return .init(flags: trial.arguments, milliseconds: ms)
                     },
                     failures: finder.trials.compactMap { trial in
                         guard case .fails(let reason) = trial.status else { return nil }
                         return reason
                     },
                     date: .now)
    }
}

extension ProblemReport {
    /// Everything the app knows now.
    static func current(_ model: AppModel) async -> ProblemReport {
        model.readLog()
        model.lists.reloadAutoSites()
        WatchStore.shared.refresh()

        var report = ProblemReport()
        report.app = BuildInfo.appVersion
        report.tpws = String(BuildInfo.zapretCommit.prefix(10))
        report.hev = String(BuildInfo.hevCommit.prefix(10))
        let version = ProcessInfo.processInfo.operatingSystemVersion
        report.system = "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        report.device = deviceModel
        report.language = Bundle.main.preferredLocalizations.first ?? "en"
        report.hasAppGroup = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) != nil

        switch model.state {
        case .stopped: report.state = "off"
        case .starting: report.state = "starting"
        case .running:
            let minutes = model.startedAt.map { Int(Date.now.timeIntervalSince($0) / 60) } ?? 0
            report.state = "on for \(minutes) min, \(model.connections) connections, \(model.hostsSeen.count) sites seen"
        case .stopping: report.state = "stopping"
        case .failed(let reason):
            report.state = "failed to start"
            report.failure = reason
        }
        report.strategy = strategy(model.selection, model)
        report.mobileStrategy = model.networks.mobileStrategy.map { strategy($0, model) }
        report.runsMobileStrategy = model.state == .running && model.networks.run.usesMobileStrategy
        report.needsRestart = model.networks.run.needsRestart
        report.settings = await settings(model)
        report.check = RecentResults.check
        report.scan = RecentResults.scan
        report.tunnelLog = model.tunnelLog
        report.tpwsErrors = model.logLines.filter { $0.kind == .error }.map(\.text)

        let watch = WatchStore.shared
        report.knownSites = model.sites.map(\.domain) + model.lists.autoSites + model.hostsSeen + RecentResults.scanSites
            + watch.settings.typed + watch.settings.opened.map(\.host) + watch.settings.sites + watch.record.opened
            + (watch.record.outage?.sites ?? []) + model.lists.subscriptions.map(\.url)
            + [UserDefaults.standard.string(forKey: "finderSites")].compactMap(\.self)
        report.knownWifi = model.networks.wifiOff
        report.knownFlags = model.customStrategies.map(\.arguments)
        return report
    }

    /// The text, made off the main thread: long lists take a moment to look for.
    @concurrent nonisolated func makeText() async -> String { text() }

    // MARK: - Parts

    private static func strategy(_ selection: StrategySelection, _ model: AppModel) -> Strategy {
        let flags = ResolvedStrategy(selection, custom: model.customStrategies).arguments
        switch selection {
        case .preset(let id):
            return Strategy(builtIn: Preset.with(id: id)?.id ?? Preset.defaultID, flags: flags)
        case .custom(let id):
            // A deleted one falls back to the default.
            return Strategy(builtIn: model.customStrategies.contains { $0.id == id } ? nil : Preset.defaultID, flags: flags)
        }
    }

    private static func settings(_ model: AppModel) async -> [(label: String, text: String)] {
        func onOff(_ value: Bool) -> String { value ? "on" : "off" }
        func count(_ entries: [SiteEntry]) -> String { "\(entries.filter(\.isEnabled).count) of \(entries.count) on" }
        func lists(_ excluded: Bool) -> String {
            let all = model.lists.subscriptions(excluded: excluded)
            let on = all.filter(\.isEnabled)
            let failed = all.filter { $0.lastError != nil }.count
            return "\(on.count) of \(all.count) on, \(on.reduce(0) { $0 + $1.count }) entries"
                + (failed > 0 ? ", \(failed) could not be updated" : "")
        }
        let prefs = AppPrefs.shared
        let watch = WatchStore.shared
        let watchText = watch.settings.isEnabled
            ? "on, \(watch.settings.sites.count) sites, \(watch.record.outage.map { "\($0.sites.count) stopped opening" } ?? "no problem found")"
            : "off"
        return [
            ("Sites", model.scope == .allSites ? "all" : "My list"),
            ("My list", count(model.includeSites)),
            ("Never Touch", count(model.excludeSites)),
            ("Subscriptions", lists(false)),
            ("Never Touch subscriptions", lists(true)),
            ("Automatic list", "\(onOff(model.lists.autoHostlist)), \(model.lists.autoSites.count) entries"),
            ("DNS", model.dns == .cloudflare ? "Cloudflare" : "Google"),
            ("Calls and games (UDP)", onOff(prefs.allowUDP)),
            ("Keep the bypass on", onOff(prefs.keepOn)),
            ("Wi-Fi networks without the bypass", "\(model.networks.wifiOff.count)"),
            ("Turn on when Zapret opens", onOff(prefs.startOnLaunch)),
            ("Share on the network", onOff(prefs.shareOnNetwork)),
            ("Log every connection", onOff(prefs.verboseLog)),
            ("Strategy watch", watchText),
            ("Network", await network()),
        ]
    }

    /// Such as "iPhone18,1".
    private static var deviceModel: String {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return "\(simulated) (simulator)" }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// The kind of network under the tunnel, and which IP versions it has.
    private static func network() async -> String {
        let monitor = NWPathMonitor()
        monitor.start(queue: .global(qos: .userInitiated))
        defer { monitor.cancel() }
        // The first answer takes a moment.
        for _ in 0..<10 where monitor.currentPath.availableInterfaces.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        let path = monitor.currentPath
        // The tunnel is an interface too, of the kind "other".
        let interface = path.availableInterfaces.first { ![.other, .loopback].contains($0.type) }
        guard path.status == .satisfied, let interface else { return path.status == .satisfied ? "other" : "no internet" }
        let kind = switch interface.type {
        case .wifi: "Wi-Fi"
        case .cellular: "cellular"
        case .wiredEthernet: "cable"
        default: "other"
        }
        let (v4, v6) = ipVersions(of: interface.name)
        return "\(kind), IPv4 \(v4 ? "yes" : "no"), IPv6 \(v6 ? "yes" : "no")"
            + (path.isConstrained ? ", Low Data Mode" : "")
    }

    /// Whether the interface has an address that reaches beyond the local link.
    /// The path itself says yes to both while the tunnel is up.
    private static func ipVersions(of name: String) -> (v4: Bool, v6: Bool) {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return (false, false) }
        defer { freeifaddrs(first) }
        var found = (v4: false, v6: false)
        for pointer in sequence(first: first, next: { $0.pointee.ifa_next }) {
            guard let address = pointer.pointee.ifa_addr, String(cString: pointer.pointee.ifa_name) == name else { continue }
            switch Int32(address.pointee.sa_family) {
            case AF_INET:
                let bytes = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin_addr) { Array($0) }
                }
                // 192.0.0.x stands for IPv4 on IPv6-only cellular networks.
                if !bytes.starts(with: [169, 254]), !bytes.starts(with: [192, 0, 0]) { found.v4 = true }
            case AF_INET6:
                let bytes = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) {
                    withUnsafeBytes(of: $0.pointee.sin6_addr) { Array($0) }
                }
                // Global addresses only: 2000::/3.
                if bytes[0] & 0xe0 == 0x20 { found.v6 = true }
            default: break
            }
        }
        return found
    }
}
