import Foundation

/// Decides when the tunnel extension checks that the strategy still opens the
/// watched sites, when a failure is real, and when to tell the person. It does
/// no networking and reads no clock: the extension sends it what happened and
/// the time, carries out the actions it returns, and calls `tick` at `nextWake`.
///
/// A check runs: open the sites → wait and open the failed ones again, next to
/// a site nobody blocks → report once. A smaller version of ZapretMac's, which
/// also tries other strategies: the extension has only one tpws.
public nonisolated struct StrategyWatch: Equatable, Sendable {
    public enum Timing {
        /// Between checks.
        public static let interval: TimeInterval = 30 * 60
        /// After turning on or joining a network.
        public static let settle: TimeInterval = 60
        /// No check starts sooner than this after another one.
        public static let minimumGap: TimeInterval = 5 * 60
        /// Before a failed site is opened again.
        public static let retry: TimeInterval = 20
    }

    /// At most this many sites are watched.
    public static let maxSites = 2
    /// Opens when there is internet, whatever the strategy.
    public static let controlSite = "iana.org"

    /// Sites that stopped opening, until they open again.
    public struct Outage: Codable, Equatable, Sendable {
        public var sites: [String]
        public var since: Date

        public init(sites: [String], since: Date) {
            self.sites = sites
            self.since = since
        }
    }

    /// What is kept between starts, and what the app shows.
    public struct Record: Codable, Equatable, Sendable {
        /// The flags of the strategy the outage belongs to.
        public var strategy = ""
        /// Sites that opened through the bypass before, with any strategy; the newest last.
        public var opened: [String] = []
        public var outage: Outage?
        public var lastCheck: Date?

        public init(strategy: String = "", opened: [String] = [], outage: Outage? = nil, lastCheck: Date? = nil) {
            self.strategy = strategy
            self.opened = opened
            self.outage = outage
            self.lastCheck = lastCheck
        }
    }

    public enum Phase: Equatable, Sendable {
        case idle
        case checking([String])
        /// Waiting to open the failed sites again.
        case waiting([String], until: Date)
        case confirming([String])
    }

    public enum Action: Equatable, Sendable {
        /// Open these sites through the bypass, then call `checked`.
        case check([String])
        /// Open these sites and the control site, then call `confirmed`.
        case confirm([String])
        /// Stop whatever was asked for before.
        case cancel
        case notify([String])
        /// Take the notification back: it is no longer true.
        case withdraw
    }

    public private(set) var record: Record
    public private(set) var phase: Phase = .idle
    public private(set) var isEnabled = false
    public private(set) var isOnline = true
    /// When the next check may start.
    public private(set) var due: Date?

    public init(record: Record = Record()) { self.record = record }

    /// When `tick` has something to do.
    public var nextWake: Date? {
        switch phase {
        case .idle: due
        case .waiting(_, let until): until
        default: nil
        }
    }

    // MARK: - What happened

    /// The bypass came up with this strategy. An outage from the same strategy
    /// goes on, so a restart does not tell the person twice.
    public mutating func started(strategy: String, isEnabled: Bool, at now: Date) -> [Action] {
        self.isEnabled = isEnabled
        settle(at: now)
        let sameStrategy = record.strategy == strategy
        record.strategy = strategy
        return sameStrategy && isEnabled ? [] : endOutage()
    }

    /// The person changed the setting or the sites.
    public mutating func settingsChanged(isEnabled: Bool, at now: Date) -> [Action] {
        self.isEnabled = isEnabled
        let actions = interrupt()
        settle(at: now)
        return isEnabled ? actions : actions + endOutage()
    }

    /// The iPhone joined another network, or lost the last one.
    public mutating func networkChanged(isOnline: Bool, at now: Date) -> [Action] {
        self.isOnline = isOnline
        let actions = interrupt()
        settle(at: now)
        return actions
    }

    /// The person's own check opened a site through the bypass.
    public mutating func siteOpened(_ host: String, at date: Date) -> [Action] {
        if !record.opened.contains(host) { addProof(host) }
        guard let outage = record.outage, date > outage.since else { return [] }
        return recovered([host])
    }

    /// `sites` are the sites to watch, most important first.
    public mutating func tick(sites: [String], at now: Date) -> [Action] {
        switch phase {
        case .waiting(let failed, let until) where until <= now:
            phase = .confirming(failed)
            return [.confirm(failed)]
        case .idle:
            guard isEnabled, isOnline, let due, due <= now else { return [] }
            let sites = Array(sites.prefix(Self.maxSites))
            // A site that is no longer watched cannot come back.
            let actions = recovered(record.outage?.sites.filter { !sites.contains($0) } ?? [])
            guard !sites.isEmpty else {
                self.due = now.addingTimeInterval(Timing.interval)
                return actions
            }
            phase = .checking(sites)
            return actions + [.check(sites)]
        default:
            return []
        }
    }

    /// Whether each site opened. A site is missing when the answer says nothing
    /// about the strategy: its name or its address does not answer at all.
    public mutating func checked(_ results: [String: Bool], at now: Date) -> [Action] {
        guard case .checking(let sites) = phase else { return [] }
        let actions = learn(from: results)
        // Only a site that opened before shows that something stopped working.
        let lost = sites.filter { results[$0] == false && record.opened.contains($0) }
        // Told once: nothing more to say until the reported sites open.
        if lost.isEmpty || record.outage != nil {
            finish(at: now)
        } else {
            phase = .waiting(lost, until: now.addingTimeInterval(Timing.retry))
        }
        return actions
    }

    /// The second try. `isOnline`: the control site opened at the same moment.
    public mutating func confirmed(_ results: [String: Bool], isOnline: Bool, at now: Date) -> [Action] {
        guard case .confirming(let sites) = phase else { return [] }
        let actions = learn(from: results)
        finish(at: now)
        let lost = sites.filter { results[$0] == false }
        guard isOnline, !lost.isEmpty else { return actions }
        record.outage = Outage(sites: lost, since: now)
        return actions + [.notify(lost)]
    }

    // MARK: - Steps

    private mutating func learn(from results: [String: Bool]) -> [Action] {
        let opened = results.filter(\.value).keys.sorted()
        for host in opened { addProof(host) }
        return recovered(opened)
    }

    private mutating func addProof(_ host: String) {
        record.opened = Array((record.opened.filter { $0 != host } + [host]).suffix(20))
    }

    /// Takes sites out of the outage; the last one ends it.
    private mutating func recovered(_ hosts: [String]) -> [Action] {
        guard var outage = record.outage else { return [] }
        outage.sites.removeAll(where: hosts.contains)
        guard outage.sites.isEmpty else {
            record.outage = outage
            return []
        }
        return endOutage()
    }

    private mutating func endOutage() -> [Action] {
        guard record.outage != nil else { return [] }
        record.outage = nil
        return [.withdraw]
    }

    /// Plans a check once the network has had a moment.
    private mutating func settle(at now: Date) {
        guard isEnabled, isOnline else {
            due = nil
            return
        }
        // A last check in the future means the clock was set back.
        let last = record.lastCheck.map { min($0, now) } ?? .distantPast
        due = max(now.addingTimeInterval(Timing.settle), last.addingTimeInterval(Timing.minimumGap))
    }

    private mutating func finish(at now: Date) {
        phase = .idle
        record.lastCheck = now
        due = now.addingTimeInterval(Timing.interval)
    }

    /// Stops the running check without a result.
    private mutating func interrupt() -> [Action] {
        guard phase != .idle else { return [] }
        phase = .idle
        return [.cancel]
    }
}

extension StrategyWatch {
    /// The sites to watch: the typed ones, else the ones the person's own checks
    /// opened (newest first), else My list. Only sites the bypass covers.
    public static func sites(typed: [String], opened: [String], listed: [String],
                             isCovered: (String) -> Bool) -> [String] {
        for hosts in [typed, opened, listed] where !hosts.isEmpty {
            let covered = Array(hosts.lazy.filter(isCovered).prefix(maxSites))
            // Typed sites are the person's choice: never watch others in their place.
            if !covered.isEmpty || hosts == typed { return covered }
        }
        return []
    }

    /// Whether the bypass changes a site's traffic: with "My list" only listed
    /// sites and their subdomains, and never an excluded one.
    public static func covers(_ host: String, allSites: Bool, isListed: (String) -> Bool,
                              isExcluded: (String) -> Bool) -> Bool {
        var name = Substring(host.lowercased())
        var listed = allSites
        while true {
            if isExcluded(String(name)) { return false }
            if !listed, isListed(String(name)) { listed = true }
            guard let dot = name.firstIndex(of: ".") else { return listed }
            name = name[name.index(after: dot)...]
        }
    }
}
