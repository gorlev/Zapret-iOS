import Foundation

/// What a problem report says, as plain values, and the text made from them.
/// The text is always in English, because the developer reads it. Everything
/// that can hold a name goes through ReportRedactor; lists appear only as counts.
nonisolated struct ProblemReport: Sendable {
    static let tunnelLines = 30
    static let errorLines = 20
    private static let lineLength = 300

    struct Strategy: Sendable {
        /// A built-in strategy's id; nil for one the person made.
        var builtIn: String?
        var flags: [String]
    }

    struct Check: Sendable {
        var address: String
        /// "opened", "site error", or "blocked".
        var verdict: String
        /// What the app showed, in its own language.
        var text: String
        var throughBypass: Bool
        var date: Date
    }

    struct Scan: Sendable {
        struct Working: Sendable {
            var flags: [String]
            var milliseconds: Int
        }

        var depth: String
        var end: String
        var sites: Int
        var tried: Int
        var planned: Int
        /// The kind of block of each site: dns, ip, dpi, none.
        var blocks: [String]
        /// The strategies that worked, fastest first.
        var working: [Working]
        /// Why the others did not, one entry per try.
        var failures: [String]
        var date: Date
    }

    // The app and the device
    var app = ""
    var tpws = ""
    var hev = ""
    var system = ""
    var device = ""
    var language = ""
    var hasAppGroup = true

    // The bypass
    var state = ""
    var failure: String?
    var strategy = Strategy(flags: [])
    /// nil: the same as on Wi-Fi.
    var mobileStrategy: Strategy?
    var runsMobileStrategy = false
    var needsRestart = false

    /// A label and its text, made only of fixed words and numbers.
    var settings: [(label: String, text: String)] = []
    var check: Check?
    var scan: Scan?

    /// The whole tunnel log and tpws's errors; the report takes the end of each.
    var tunnelLog: [String] = []
    var tpwsErrors: [String] = []

    // Never shown: what to look for and remove.
    var knownSites: [String] = []
    var knownWifi: [String] = []
    var knownFlags: [[String]] = []

    func text(now: Date = .now) -> String {
        var redactor = ReportRedactor(sites: knownSites + [check?.address].compactMap(\.self), wifi: knownWifi,
                                      flags: knownFlags + [strategy.flags, mobileStrategy?.flags ?? []])
        var out = ["Zapret for iOS problem report", ""]
        func add(_ label: String, _ text: String) { out.append("\(label): \(text)") }

        add("App", app)
        add("Engines", "tpws \(tpws), hev-socks5-tunnel \(hev)")
        add("Device", "\(device), iOS \(system)")
        add("App language", language)
        if !hasAppGroup { add("App Group", "missing (the app was signed without it)") }

        out.append("")
        add("Bypass", state)
        if let failure { add("Last failure", Self.short(redactor.line(failure))) }
        add("Strategy", Self.describe(strategy, &redactor))
        add("On mobile data", mobileStrategy.map { Self.describe($0, &redactor) } ?? "the same")
        if runsMobileStrategy { add("Running now", "the mobile data strategy") }
        if needsRestart { add("Waiting", "a restart for the other network's strategy") }
        for (label, text) in settings { add(label, text) }

        out.append("")
        if let check {
            add("Last site check", "\(redactor.site(check.address)) \(check.verdict), "
                + (check.throughBypass ? "bypass on" : "bypass off") + ", \(Self.ago(check.date, now))")
            add("It said", Self.short(redactor.line(check.text)))
        } else {
            add("Last site check", "none since the app opened")
        }
        if let scan { out += Self.lines(scan, now, &redactor) } else { add("Last strategy scan", "none since the app opened") }

        out += Self.log("Tunnel log", tunnelLog, last: Self.tunnelLines, &redactor)
        out += Self.log("tpws errors", tpwsErrors, last: Self.errorLines, &redactor)
        return out.joined(separator: "\n")
    }

    // MARK: - Parts

    private static func describe(_ strategy: Strategy, _ redactor: inout ReportRedactor) -> String {
        let flags = redactor.flags(strategy.flags)
        return (strategy.builtIn.map { "built-in \($0)" } ?? "custom") + ", " + (flags.isEmpty ? "no flags" : short(flags))
    }

    private static func lines(_ scan: Scan, _ now: Date, _ redactor: inout ReportRedactor) -> [String] {
        var out = ["Last strategy scan: \(scan.depth), \(scan.end), \(ago(scan.date, now)), \(scan.sites) sites, "
            + "\(scan.tried) of \(scan.planned) tried, \(scan.working.count) worked"]
        if !scan.blocks.isEmpty { out.append("Kind of block: " + scan.blocks.joined(separator: ", ")) }
        for trial in scan.working.prefix(3) {
            out.append("Worked in \(trial.milliseconds) ms: " + short(redactor.flags(trial.flags)))
        }
        var reasons: [String: Int] = [:]
        for failure in scan.failures { reasons[redactor.line(failure), default: 0] += 1 }
        for (reason, count) in reasons.sorted(by: { ($1.value, $0.key) < ($0.value, $1.key) }).prefix(3) {
            out.append("Failed (\(count)x): " + short(reason))
        }
        return out
    }

    private static func log(_ title: String, _ lines: [String], last: Int, _ redactor: inout ReportRedactor) -> [String] {
        var out: [(text: String, count: Int)] = []
        for line in lines.suffix(last) {
            let text = short(redactor.line(line))
            if out.last?.text == text { out[out.count - 1].count += 1 } else { out.append((text, 1)) }
        }
        let shown = out.map { $0.count > 1 ? "\($0.text) (\($0.count)x)" : $0.text }
        return ["", "\(title) (last \(last) lines):"] + (shown.isEmpty ? ["empty"] : shown)
    }

    /// Cuts only text that is already redacted: half a name would not be found.
    private static func short(_ text: String) -> String {
        text.count > lineLength ? text.prefix(lineLength) + "…" : text
    }

    private static func ago(_ date: Date, _ now: Date) -> String {
        "\(max(0, Int(now.timeIntervalSince(date) / 60))) min ago"
    }
}
