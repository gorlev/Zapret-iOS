// When the strategy watch checks, and when a failure counts. Run with tools/check-watch.sh.
import Foundation

let start = Date(timeIntervalSinceReferenceDate: 0)
let site = "discord.com", other = "x.com"
@MainActor func after(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }
@MainActor func expect(_ ok: Bool, _ what: String, line: Int = #line) { precondition(ok, "line \(line): \(what)") }

/// On, with `site` opened before, and due at 60 s.
@MainActor func watch(enabled: Bool = true, opened: [String] = [site]) -> StrategyWatch {
    var w = StrategyWatch(record: .init(strategy: "a", opened: opened))
    expect(w.started(strategy: "a", isEnabled: enabled, at: start) == [], "a start says nothing")
    return w
}

/// Runs a due check that fails twice while there is internet. Returns when it ended.
@MainActor func fail(_ w: inout StrategyWatch, at time: Date) -> Date {
    expect(w.tick(sites: [site], at: time) == [.check([site])], "checks")
    expect(w.checked([site: false], at: time) == [], "waits after one failure")
    let again = time.addingTimeInterval(20)
    expect(w.nextWake == again, "tries again after 20 s")
    expect(w.tick(sites: [site], at: again) == [.confirm([site])], "confirms")
    expect(w.confirmed([site: false], isOnline: true, at: again) == [.notify([site])], "reports")
    return again
}

do { // After settling, then every half hour.
    var w = watch()
    expect(w.nextWake == after(60), "settles")
    expect(w.tick(sites: [site], at: after(59)) == [], "not early")
    expect(w.tick(sites: [site], at: after(60)) == [.check([site])], "due")
    expect(w.checked([site: true], at: after(61)) == [], "quiet when it opens")
    expect(w.nextWake == after(61 + 1800) && w.record.lastCheck == after(61), "half an hour later")
}
do { // Nothing runs while turned off or offline.
    var off = watch(enabled: false)
    expect(off.nextWake == nil && off.tick(sites: [site], at: after(9999)) == [], "off")
    var offline = watch()
    _ = offline.networkChanged(isOnline: false, at: start)
    expect(offline.nextWake == nil && offline.tick(sites: [site], at: after(9999)) == [], "offline")
}
do { // A site that never opened raises no alarm, and starts to count once it opens.
    var w = watch(opened: [])
    _ = w.tick(sites: [site], at: after(60))
    expect(w.checked([site: false], at: after(61)) == [] && w.phase == .idle && w.record.outage == nil, "never opened")
    _ = w.tick(sites: [site], at: after(1861))
    _ = w.checked([site: true], at: after(1861))
    _ = fail(&w, at: after(1861 + 1800))
}
do { // At most two sites.
    var w = watch()
    expect(w.tick(sites: ["a.com", "b.com", "c.com"], at: after(60)) == [.check(["a.com", "b.com"])], "two sites")
}
do { // A failure that passes, no internet, and a site that is down are not reported.
    for (result, online) in [(true, true), (false, false), (nil, true)] as [(Bool?, Bool)] {
        var w = watch()
        _ = w.tick(sites: [site], at: after(60))
        _ = w.checked([site: false], at: after(61))
        _ = w.tick(sites: [site], at: after(81))
        let results = result.map { [site: $0] } ?? [:]
        expect(w.confirmed(results, isOnline: online, at: after(82)) == [], "not reported")
        expect(w.phase == .idle && w.record.outage == nil, "no outage")
    }
    var w = watch()
    _ = w.tick(sites: [site], at: after(60))
    expect(w.checked([:], at: after(61)) == [] && w.phase == .idle, "no answer from the address: no retry")
}
do { // One notification per outage; it goes away when the site opens.
    var w = watch()
    var time = fail(&w, at: after(60)).addingTimeInterval(1800)
    expect(w.tick(sites: [site], at: time) == [.check([site])], "still checks")
    expect(w.checked([site: false], at: time) == [] && w.phase == .idle, "says it once")
    time += 1800
    _ = w.tick(sites: [site], at: time)
    expect(w.checked([site: true], at: time) == [.withdraw] && w.record.outage == nil, "opens again")
    _ = fail(&w, at: time.addingTimeInterval(1800))
}
do { // With two sites, the notification stays until both open.
    var w = watch(opened: [site, other])
    _ = w.tick(sites: [site, other], at: after(60))
    _ = w.checked([site: false, other: false], at: after(60))
    _ = w.tick(sites: [site, other], at: after(80))
    expect(w.confirmed([site: false, other: false], isOnline: true, at: after(80)) == [.notify([site, other])], "both")
    _ = w.tick(sites: [site, other], at: after(1880))
    expect(w.checked([site: true, other: false], at: after(1880)) == [], "one is back")
    expect(w.record.outage?.sites == [other], "the other is not")
    _ = w.tick(sites: [site, other], at: after(3680))
    expect(w.checked([site: true, other: true], at: after(3680)) == [.withdraw], "both are back")
}
do { // A restart with the same strategy is the same outage; another strategy is a new start.
    var w = watch()
    let time = fail(&w, at: after(60))
    let saved = try JSONDecoder().decode(StrategyWatch.Record.self, from: JSONEncoder().encode(w.record))
    expect(saved == w.record, "saved as it was")
    var same = StrategyWatch(record: saved)
    expect(same.started(strategy: "a", isEnabled: true, at: time) == [] && same.record.outage != nil, "same strategy")
    expect(same.nextWake == time.addingTimeInterval(300), "five minutes after the last check")
    var changed = StrategyWatch(record: saved)
    expect(changed.started(strategy: "b", isEnabled: true, at: time) == [.withdraw], "new strategy")
    expect(changed.record.outage == nil && changed.record.opened == [site], "what opened still counts")
    var off = StrategyWatch(record: saved)
    expect(off.started(strategy: "a", isEnabled: false, at: time) == [.withdraw], "turned off meanwhile")
}
do { // A network change stops a running check and starts over.
    var w = watch()
    _ = w.tick(sites: [site], at: after(60))
    expect(w.networkChanged(isOnline: true, at: after(65)) == [.cancel], "cancels")
    expect(w.nextWake == after(125), "settles again")
    expect(w.checked([site: false], at: after(66)) == [] && w.phase == .idle, "a late answer changes nothing")
    let time = fail(&w, at: after(125))
    expect(w.networkChanged(isOnline: true, at: time.addingTimeInterval(10)) == [], "keeps the outage")
    expect(w.record.outage != nil && w.nextWake == time.addingTimeInterval(300), "not right after a check")
}
do { // Turning it off takes the notification back.
    var w = watch()
    let time = fail(&w, at: after(60))
    expect(w.settingsChanged(isEnabled: false, at: time) == [.withdraw] && w.nextWake == nil, "off")
}
do { // The person's own check ends an outage, but not one from before it.
    var w = watch()
    let time = fail(&w, at: after(60))
    expect(w.siteOpened(site, at: after(1)) == [] && w.record.outage != nil, "an older check")
    expect(w.siteOpened(site, at: time.addingTimeInterval(1)) == [.withdraw], "a newer check")
    var fresh = watch(opened: [])
    _ = fresh.siteOpened(site, at: start)
    expect(fresh.record.opened == [site], "counts as opened")
}
do { // A site no longer watched does not keep the outage.
    var w = watch()
    let time = fail(&w, at: after(60)).addingTimeInterval(1800)
    expect(w.tick(sites: [other], at: time) == [.withdraw, .check([other])], "not watched")
}
do { // The clock was set back: the next check does not wait for the old time.
    var w = StrategyWatch(record: .init(strategy: "a", lastCheck: after(99999)))
    _ = w.started(strategy: "a", isEnabled: true, at: start)
    expect(w.nextWake == after(300), "set back")
}
do { // Which sites are watched.
    func pick(_ typed: [String], _ opened: [String], _ listed: [String], covered: Set<String>? = nil) -> [String] {
        StrategyWatch.sites(typed: typed, opened: opened, listed: listed) { covered?.contains($0) ?? true }
    }
    expect(pick(["a.com"], ["b.com"], ["c.com"]) == ["a.com"], "typed first")
    expect(pick([], ["b.com"], ["c.com"]) == ["b.com"], "then opened")
    expect(pick([], [], ["c.com", "d.com", "e.com"]) == ["c.com", "d.com"], "then My list, two")
    expect(pick([], ["b.com"], ["c.com"], covered: ["c.com"]) == ["c.com"], "only covered")
    expect(pick(["a.com"], ["b.com"], [], covered: ["b.com"]) == [], "never in place of typed ones")
    expect(pick([], [], []) == [], "nothing")
}
do { // Only sites the bypass changes.
    func covers(_ host: String, all: Bool) -> Bool {
        StrategyWatch.covers(host, allSites: all, isListed: ["discord.com"].contains, isExcluded: ["cdn.discord.com"].contains)
    }
    expect(covers("Discord.com", all: false) && covers("www.discord.com", all: false), "listed")
    expect(!covers("a.cdn.discord.com", all: false) && !covers("x.com", all: false), "excluded or not listed")
    expect(covers("x.com", all: true) && !covers("cdn.discord.com", all: true), "all sites")
}
print("watch ok")
