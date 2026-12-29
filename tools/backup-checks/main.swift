// What a backup file may hold. Run with tools/check-backup.sh. mac-backup.json
// was written by ZapretMac's own Backup code.
import Foundation

func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { print("FAIL line \(line): \(what)"); exit(1) }
}

let accents: Set<String> = ["petrol", "mint"]
let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

func read(_ text: String) throws -> Backup { try Backup.read(Data(text.utf8), accents: accents) }
func failure(_ text: String) -> Backup.Failure? {
    do { _ = try read(text); return nil } catch { return error as? Backup.Failure }
}

/// A file with these settings and entries.
func file(app: String = "ZapretMac", settings: [String: Any] = [:], strategies: [Any] = [], sites: [Any] = [],
          subscriptions: [Any] = []) -> String {
    let object: [String: Any] = ["app": app, "version": 1, "settings": settings, "strategies": strategies,
                                 "sites": sites, "subscriptions": subscriptions]
    return String(decoding: try! JSONSerialization.data(withJSONObject: object), as: UTF8.self)
}

// A file the Mac wrote.
let mac = try Backup.read(Data(contentsOf: URL(filePath: CommandLine.arguments[1])), accents: accents)
check(mac.skipped == 0, "nothing skipped")
check(mac.strategies.map(\.id) == [id] && mac.sites.count == 2 && mac.subscriptions.count == 1, "Mac entries")
check(mac.settings.strategy == "custom:\(id.uuidString)" && mac.settings.scope == .listOnly, "Mac strategy and scope")
check(mac.settings.accent == "petrol" && mac.settings.dns == nil && mac.settings.verboseLog == false, "Mac settings")

// Ours reads back, is shaped like the Mac's, and turns nothing on.
var ours = mac
ours.settings.dns = .google
let (data, leftOut) = try ours.data()
check(leftOut == 0, "nothing left out")
check(try Backup.read(data, accents: accents) == ours, "round trip")
let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
let settings = json["settings"] as! [String: Any]
check(json["app"] as? String == "ZapretMac" && json["version"] as? Int == 1, "header")
check(settings["startOnLaunch"] as? Bool == false && settings["accent"] as? String == "system", "Mac values")
for key in ["port", "strategy", "scope", "systemProxy", "startOnLaunch", "keepInMenuBar", "verboseLog",
            "autoHostlist", "testURL", "finderSites", "accent"] {
    check(settings[key] != nil, "the Mac needs \(key)")
}
check(try read(file(app: "ZapretiOS")).skipped == 0, "our own name")

// Bad files are refused whole.
for text in ["", "[]", "{}", "not json", #"{"app":"Other","version":1}"#, #"{"app":"ZapretMac","version":0}"#] {
    check(failure(text) == .notBackup, "not a backup: \(text)")
}
check(failure(#"{"app":"ZapretMac","version":2,"other":true}"#) == .newerVersion, "newer version")
check(failure(#"{"app":"ZapretMac","version":1}"#) == .damaged, "no entries")
check(failure(file() + String(repeating: " ", count: Backup.maxBytes)) == .tooLarge, "oversize")
check(failure(file(subscriptions: Array(repeating: 1, count: Backup.maxSubscriptions + 1))) == .tooMany, "too many")
check(failure(String(repeating: "[", count: 100_000)) == .notBackup, "deeply nested")

// Strategies may only change traffic.
let hostile = [
    "--bind-addr=0.0.0.0", "--port 80", "--port=80", "--debug=@/tmp/x", "--hostlist=/etc/hosts", "--ipset=/etc/hosts",
    "--hostlist-auto=/tmp/x", "--hostlist-exclude=/tmp/x", "--pidfile=/tmp/x", "--daemon", "--user=root", "--socks",
    "--connect-bind-addr=10.0.0.1", "--bind-iface4=en0", "-port=1", "--hostl=/etc/hosts", "stray", "--split-pos",
    "--oob --pidfile=/tmp/x", "--split-pos=1 --new --debug=1", "--mss=100", "@/tmp/config",
    "\"--debug=@/tmp/x\"", "--split-pos=1\u{0}--debug=1", "--comment x", "--split-pos=1\n--daemon",
]
for flags in hostile {
    let backup = try read(file(settings: ["strategy": "custom:\(id.uuidString)"],
                               strategies: [["id": id.uuidString, "name": "x", "commandLine": flags]]))
    check(backup.strategies.isEmpty && backup.skipped == 1 && backup.settings.strategy == nil, "hostile: \(flags)")
}
for preset in Preset.all {
    check(Backup.isAcceptable(.init(id: id, name: "", commandLine: preset.commandLine)), "preset \(preset.id)")
}

// A bad entry is skipped and counted; the rest is kept.
let good: [String: Any] = ["id": id.uuidString, "name": "a\nb", "commandLine": "--oob"]
let mixed = try read(file(
    settings: ["strategy": "preset:none", "scope": "some", "accent": "plaid", "finderSites": "file:///etc/passwd",
               "verboseLog": "yes", "startOnLaunch": true, "keepOn": true, "shareOnNetwork": true],
    strategies: [good, good, ["name": "no id"], 7],
    sites: [["domain": "https://WWW.Example.com/x", "excluded": false, "enabled": true],
            ["domain": "example.com", "excluded": false, "enabled": true],
            ["domain": "not a domain", "excluded": false, "enabled": true], "text"],
    subscriptions: [["url": "http://example.com/a.txt", "name": "", "kind": "domains", "excluded": false, "enabled": true],
                    ["url": "file:///tmp/a.txt", "name": "", "kind": "domains", "excluded": false, "enabled": true],
                    ["url": "ftp://example.com/a.txt", "name": "", "kind": "domains", "excluded": false, "enabled": true],
                    ["url": "https://example.com/a.txt", "name": "", "kind": "other", "excluded": false, "enabled": true]]))
check(mixed.settings == Backup.Settings(), "bad settings are ignored")
check(mixed.strategies.map(\.name) == ["a b"], "one good strategy")
check(mixed.sites.map(\.domain) == ["example.com"], "sites cleaned, once each")
check(mixed.subscriptions.map(\.url) == ["http://example.com/a.txt"], "only web lists")
check(mixed.skipped == 3 + 2 + 3, "counted \(mixed.skipped)")

// The export holds only what an import takes.
var bad = mac
bad.strategies.append(.init(id: UUID(), name: "", commandLine: "--bind-addr=0.0.0.0"))
bad.subscriptions.append(.init(url: "file:///tmp/a.txt", name: "", kind: "domains", excluded: false, enabled: true))
bad.subscriptions.append(.init(url: "http://example.com/a.txt", name: "", kind: "domains", excluded: false, enabled: true))
bad.settings.strategy = "custom:\(bad.strategies.last!.id.uuidString)"
let cut = try bad.data()
let back = try Backup.read(cut.data, accents: accents)
check(cut.leftOut == 3 && back.skipped == 0, "left out")
check(back.settings.strategy == "preset:\(Preset.defaultID)", "falls back to the default")

// Adding and replacing.
typealias Row = (key: String, value: Int, note: Int)
func merged(replacing: Bool) -> [[Int]] {
    Backup.merge([Row("a", 1, 9), Row("b", 2, 9)], [Row("b", 3, 0), Row("c", 4, 0), Row("c", 5, 0)],
                 replacing: replacing, key: \.key) { old, new in old.value = new.value }
        .map { [$0.value, $0.note] }
}
check(merged(replacing: false) == [[1, 9], [2, 9], [4, 0]], "add keeps what is here")
check(merged(replacing: true) == [[3, 9], [4, 0]], "replace is the file's")

print("backup ok")
