import Foundation

/// Settings, strategies, sites, and subscriptions as one JSON file, in
/// ZapretMac's format so files work in both directions. A file is untrusted
/// input: a bad entry is left out and counted, a bad file is refused.
///
/// Anything that starts the bypass or shares it on the network is never read
/// from a file.
struct Backup: Equatable, Sendable {
    static let currentVersion = 1
    /// ZapretMac refuses every other name, so this is what gets written.
    static let writtenApp = "ZapretMac"
    static let readApps: Set<String> = [writtenApp, "ZapretiOS"]
    static let maxBytes = 8 << 20
    /// Lower than the Mac's 200,000: iOS keeps the sites in the app's defaults.
    static let maxSites = 50_000
    static let maxStrategies = 1_000
    static let maxSubscriptions = 100

    /// What a file says about settings. nil: it says nothing usable.
    struct Settings: Equatable, Sendable {
        /// "preset:<id>" or "custom:<UUID>".
        var strategy: String?
        var scope: Scope?
        var dns: DNSChoice?
        var verboseLog: Bool?
        var autoHostlist: Bool?
        /// An accent id of this app (the Mac calls Petrol "system").
        var accent: String?
        var finderSites: String?
    }

    struct Strategy: Codable, Equatable, Sendable {
        var id: UUID
        var name: String
        var commandLine: String
    }

    struct Site: Codable, Equatable, Sendable {
        var domain: String
        var excluded: Bool
        var enabled: Bool
    }

    struct Subscription: Codable, Equatable, Sendable {
        var url: String
        var name: String
        var kind: String
        var excluded: Bool
        var enabled: Bool
    }

    enum Failure: Error, Equatable {
        case notBackup, newerVersion, tooLarge, damaged, tooMany
    }

    var settings = Settings()
    var strategies: [Strategy] = []
    var sites: [Site] = []
    var subscriptions: [Subscription] = []
    /// Entries of the file that were not accepted.
    var skipped = 0

    // MARK: - Reading

    static func read(_ data: Data, accents: Set<String>) throws -> Backup {
        struct Header: Decodable { let app: String; let version: Int }
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        guard let header = try? JSONDecoder().decode(Header.self, from: data),
              readApps.contains(header.app), header.version >= 1 else { throw Failure.notBackup }
        guard header.version <= currentVersion else { throw Failure.newerVersion }
        guard let file = try? JSONDecoder().decode(Incoming.self, from: data) else { throw Failure.damaged }
        guard file.strategies.count <= maxStrategies, file.sites.count <= maxSites,
              file.subscriptions.count <= maxSubscriptions else { throw Failure.tooMany }

        var out = Backup()

        var ids = Set<UUID>()
        for case let strategy? in file.strategies.map(\.value) where isAcceptable(strategy) && ids.insert(strategy.id).inserted {
            out.strategies.append(Strategy(id: strategy.id, name: cleanName(strategy.name), commandLine: strategy.commandLine))
        }
        out.skipped += file.strategies.count - out.strategies.count

        var seenSites = Set<String>()
        for item in file.sites {
            guard let site = item.value, let domain = normalize(site.domain) else {
                out.skipped += 1
                continue
            }
            if seenSites.insert("\(site.excluded) \(domain)").inserted {
                out.sites.append(Site(domain: domain, excluded: site.excluded, enabled: site.enabled))
            }
        }

        var seenLists = Set<String>()
        for item in file.subscriptions {
            guard var list = item.value, ListKind(rawValue: list.kind) != nil, let url = webURL(list.url) else {
                out.skipped += 1
                continue
            }
            list.url = url
            list.name = cleanName(list.name)
            if seenLists.insert("\(list.excluded) \(list.kind) \(url)").inserted { out.subscriptions.append(list) }
        }

        let s = file.settings
        if let choice = s.strategy, resolves(choice, in: out.strategies) { out.settings.strategy = choice }
        out.settings.scope = s.scope.flatMap(Scope.init)
        out.settings.dns = s.dns.flatMap(DNSChoice.init)
        out.settings.verboseLog = s.verboseLog
        out.settings.autoHostlist = s.autoHostlist
        if let accent = s.accent.map({ $0 == "system" ? "petrol" : $0 }), accents.contains(accent) {
            out.settings.accent = accent
        }
        if let text = s.finderSites, isWebText(text) { out.settings.finderSites = text }
        return out
    }

    // MARK: - Writing

    /// The file's bytes, and how many items it cannot hold: what an import
    /// (here or on the Mac) would refuse stays out.
    func data() throws -> (data: Data, leftOut: Int) {
        let keptStrategies = strategies.filter(Self.isAcceptable).prefix(Self.maxStrategies)
            .map { Strategy(id: $0.id, name: Self.cleanName($0.name), commandLine: $0.commandLine) }
        let keptSites = sites.filter { Self.normalize($0.domain) != nil }.prefix(Self.maxSites)
        // ZapretMac takes only https lists.
        let keptLists = subscriptions
            .filter { ListKind(rawValue: $0.kind) != nil && Self.webURL($0.url) == $0.url && $0.url.lowercased().hasPrefix("https:") }
            .prefix(Self.maxSubscriptions)
            .map { Subscription(url: $0.url, name: Self.cleanName($0.name), kind: $0.kind,
                                excluded: $0.excluded, enabled: $0.enabled) }

        var strategy = settings.strategy ?? ""
        if !Self.resolves(strategy, in: keptStrategies) { strategy = "preset:\(Preset.defaultID)" }
        let finderSites = settings.finderSites.flatMap { Self.isWebText($0) ? $0 : nil } ?? "https://discord.com"
        let accent = settings.accent ?? "petrol"
        // The Mac's reader requires its own settings too: they get the Mac's
        // defaults. Nothing here may turn something on by itself.
        let file = Outgoing(
            app: Self.writtenApp, version: Self.currentVersion,
            settings: .init(port: 1088, strategy: strategy, scope: (settings.scope ?? .allSites).rawValue,
                            systemProxy: true, startOnLaunch: false, keepInMenuBar: true,
                            verboseLog: settings.verboseLog ?? true, autoHostlist: settings.autoHostlist ?? false,
                            testURL: "https://discord.com", finderSites: finderSites,
                            accent: accent == "petrol" ? "system" : accent, dns: settings.dns?.rawValue),
            strategies: keptStrategies, sites: Array(keptSites), subscriptions: keptLists)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let leftOut = strategies.count - keptStrategies.count + sites.count - keptSites.count
            + subscriptions.count - keptLists.count
        return (try encoder.encode(file), leftOut)
    }

    // MARK: - Merging

    /// Joins the file's items with the ones here. Adding keeps every item here
    /// as it is; replacing leaves exactly the file's, and an item that is here
    /// already keeps what the file does not say (`update`).
    static func merge<Item, Key: Hashable>(_ here: [Item], _ incoming: [Item], replacing: Bool,
                                           key: (Item) -> Key, update: (inout Item, Item) -> Void) -> [Item] {
        var known = Dictionary(here.map { (key($0), $0) }, uniquingKeysWith: { first, _ in first })
        var seen = replacing ? [] : Set(here.map(key))
        var out = replacing ? [] : here
        for item in incoming where seen.insert(key(item)).inserted {
            if replacing, var old = known.removeValue(forKey: key(item)) {
                update(&old, item)
                out.append(old)
            } else {
                out.append(item)
            }
        }
        return out
    }

    // MARK: - Rules

    /// tpws flags that only change or choose traffic, as on the Mac. Flags that
    /// open ports, pick addresses or users, or read and write files are refused.
    private static let valueFlags: Set<String> = [
        "hostspell", "hostpad", "split-http-req", "split-tls", "split-pos", "oob-data", "tlsrec", "tlsrec-pos",
        "tamper-start", "tamper-cutoff", "filter-l3", "filter-tcp", "filter-l7", "mss",
        "hostlist-domains", "hostlist-exclude-domains", "ipset-ip", "ipset-exclude-ip",
    ]
    private static let plainFlags: Set<String> = [
        "hostcase", "hostdot", "hostnospace", "domcase", "split-any-protocol", "disorder", "oob", "methodspace",
        "methodeol", "hosttab", "unixeol", "new", "skip", "comment", "fix-seg", "skip-nodelay", "nosplice",
    ]

    private static func hasOnlyTrafficFlags(_ arguments: [String]) -> Bool {
        var takesNext = false
        for argument in arguments {
            if takesNext { takesNext = false; continue }
            guard argument.hasPrefix("--") else { return false }
            let parts = argument.dropFirst(2).split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let name = String(parts.first ?? "")
            if valueFlags.contains(name) {
                takesNext = parts.count == 1
            } else if !plainFlags.contains(name) {
                return false
            }
        }
        return !takesNext
    }

    /// Both this app's check and the Mac's narrower list must agree.
    static func isAcceptable(_ strategy: Strategy) -> Bool {
        let line = strategy.commandLine
        guard line.count <= 4_000, !line.unicodeScalars.contains(where: { $0.value < 32 && $0 != "\t" }) else { return false }
        // What the tunnel would run, and what the Mac reads after its editor's form.
        let words = CommandLineWords.split(line)
        return StrategyCheck.isValid(words) && hasOnlyTrafficFlags(words)
            && hasOnlyTrafficFlags(StrategyOptions(commandLine: line).arguments)
    }

    private static func resolves(_ choice: String, in strategies: [Strategy]) -> Bool {
        if choice.hasPrefix("preset:") { return Preset.with(id: String(choice.dropFirst(7))) != nil }
        return strategies.contains { "custom:\($0.id.uuidString)" == choice }
    }

    private static func normalize(_ domain: String) -> String? {
        guard domain.count <= 253 else { return nil }
        return IPRanges.normalize(domain) ?? Domains.normalize(domain)
    }

    /// A list address to download: http or https, never a file.
    private static func webURL(_ text: String) -> String? {
        guard text.count <= 2_000, let url = SiteListSubscription.url(from: text),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url.absoluteString
    }

    /// Host names or web addresses, never another scheme.
    private static func isWebText(_ text: String) -> Bool {
        guard text.count <= 4_000, !text.unicodeScalars.contains(where: { $0.value < 32 && !"\n\r\t".unicodeScalars.contains($0) })
        else { return false }
        return Domains.pieces(text).allSatisfy { piece in
            guard let range = piece.range(of: "://") else { return true }
            return ["http", "https"].contains(piece[..<range.lowerBound].lowercased())
        }
    }

    /// One line, not longer than the Mac accepts.
    private static func cleanName(_ name: String) -> String {
        var out = String(name.map { $0.isNewline || $0 == "\t" ? " " : $0 })
        // The Mac counts characters.
        if out.count > 200 { out = String(out.prefix(200)) }
        return out
    }

    // MARK: - The JSON

    /// Reads as nil instead of failing the whole file.
    private struct Lossy<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
    }

    private struct Incoming: Decodable {
        struct Settings: Decodable {
            var strategy, scope, dns, accent, finderSites: String?
            var verboseLog, autoHostlist: Bool?

            init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                strategy = try? c.decode(String.self, forKey: .strategy)
                scope = try? c.decode(String.self, forKey: .scope)
                dns = try? c.decode(String.self, forKey: .dns)
                accent = try? c.decode(String.self, forKey: .accent)
                finderSites = try? c.decode(String.self, forKey: .finderSites)
                verboseLog = try? c.decode(Bool.self, forKey: .verboseLog)
                autoHostlist = try? c.decode(Bool.self, forKey: .autoHostlist)
            }

            enum CodingKeys: CodingKey { case strategy, scope, dns, accent, finderSites, verboseLog, autoHostlist }
        }

        let settings: Settings
        let strategies: [Lossy<Strategy>]
        let sites: [Lossy<Site>]
        let subscriptions: [Lossy<Subscription>]
    }

    private struct Outgoing: Encodable {
        struct Settings: Encodable {
            let port: Int
            let strategy, scope: String
            let systemProxy, startOnLaunch, keepInMenuBar, verboseLog, autoHostlist: Bool
            let testURL, finderSites, accent: String
            /// Ours only; the Mac skips it.
            let dns: String?
        }

        let app: String
        let version: Int
        let settings: Settings
        let strategies: [Strategy]
        let sites: [Site]
        let subscriptions: [Subscription]
    }
}
