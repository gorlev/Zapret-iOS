// What a problem report may and may not hold. Run with tools/check-report.sh;
// with --print it shows the sample report.
import Foundation

nonisolated(unsafe) var failed = 0
func expect(_ got: String, _ want: String, line: Int = #line) {
    if got != want { failed += 1; print("line \(line):\n  got  \(got)\n  want \(want)") }
}
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failed += 1; print("line \(line): \(what)") }
}
/// One line in a report of its own.
func one(_ text: String, sites: [String] = [], wifi: [String] = [], flags: [[String]] = []) -> String {
    var redactor = ReportRedactor(sites: sites, wifi: wifi, flags: flags)
    return redactor.line(text)
}
func flags(_ text: String) -> String {
    var redactor = ReportRedactor()
    return redactor.flags(text.split(separator: " ").map(String.init))
}
let group = "/private/var/mobile/Containers/Shared/AppGroup/0F6A1B2C-1111-2222-3333-444455556666"

// Site names, in every way they are written
expect(one("could not open example.com today"), "could not open site-1 today")
expect(one("a.example.com b.example.com A.Example.COM"), "site-1 site-2 site-1")
expect(one("example.com. and *.example.com, example.com:443 example.com:8443"), "site-1. and site-1, site-1:443 site-1:port")
expect(one("пример.рф xn--e1afmkfd.xn--p1ai müller.de i❤.ws 例え。テスト"), "site-1 site-2 site-3 site-4 site-5")
expect(one("mu\u{308}ller.de m\u{fc}ller.de exa\u{ad}mple.com example.com"), "site-1 site-1 site-2 site-2")
expect(one("example%2Ecom example.com"), "site-1 site-1")
expect(one("https://user:pw@www.example.com:8443/watch?v=secret#x."), "https://site-1:port/….")
expect(one("(https://example.com/it's/secret), http://intranet/wiki"), "(https://site-1/…), http://site-2/…")
expect(one("socks5://192.168.1.20:10808 https://[2001:db8::7]:443/a"), "socks5://ip-1:port https://ip-2:443/…")
expect(one("example.com/private/page?id=7 example.com?q=a"), "site-1 site-1")
expect(one("printer:8080/secret nas/photos/holiday x?token=abc"), "site-1 [path] [removed]")
expect(one("mail me@example.com now"), "mail [removed] now")
expect(one("discord.com'a bağlanılamadı"), "site-1'a bağlanılamadı")
expect(one("my-school.k12.tr 4.3.2.1.in-addr.arpa ec2-1-2-3-4.aws.com v1.2.3.4"), "site-1 site-2 site-3 site-4")

// Addresses
expect(one("from 192.168.1.20:52144 to 192.168.1.20:443"), "from ip-1:port to ip-1:443")
expect(one("10.0.0.0/8 2001:db8::/32 fe80::1%en0 fe80::1 [fe80::1%en0]:80"), "ip-1 ip-2 ip-3 ip-3 ip-3:80")
expect(one("::ffff:10.1.2.3 2001:DB8:0:0:0:0:0:1 a4:83:e7:01:02:03"), "ip-1 ip-2 ip-3")

// What stays readable
for line in ["Tunnel up.", "Stopping (reason 1).", "tpws exited with code 0.", "TLS record layer version : TLS 1.3",
             "Socket fd=7 (local) connected from 127.0.0.1:52344", "TLS ALPN ext : h2,http/1.1", "bind: Address already in use",
             "Loaded 12 ip/subnets from ipset.txt", "[::1]:443 1.1.1.1 cloudflare-dns.com dns.google",
             "The network changed (en0 to pdp_ip0).", "desync profile search for tcp target=127.0.0.1:443",
             "[12:34:56] Tunnel up.", "[3:45:12\u{202F}PM] Tunnel up.", "[15.45.12] Tunnel up.", "at 12:34:56",
             "auto hostlist (profile 1) : fail threshold reached.", "ipcache_put_hostname: out of memory",
             "hostname dup : out of memory", "WARNING ! segmentation failed. total fails : 3"] {
    expect(one(line), line)
}

// tpws's own lines (Vendor/zapret/tpws), with names that have no dots
for (line, want) in [
    ("desync profile search for tcp target=93.184.216.34:443 l7proto=tls hostname='nas'",
     "desync profile search for tcp target=ip-1:443 l7proto=tls hostname='site-1'"),
    ("request hostname: nas", "request hostname: site-1"),
    ("hostname cached (is_ip=0): nas", "hostname cached (is_ip=0): site-1"),
    ("got cached hostname (is_ip=1): 10.0.0.9", "got cached hostname (is_ip=1): ip-1"),
    ("incoming RST detected for hostname nas", "incoming RST detected for hostname site-1"),
    ("hostlist check for nas : [\(group)/hostlist.txt] include positive", "hostlist check for site-1 : [hostlist.txt] include positive"),
    ("* hostlist check for profile 1", "* hostlist check for profile 1"),
    ("negative : strict_mismatch : nas != router", "negative : strict_mismatch : site-1 != site-2"),
    ("auto hostlist (profile 1) : nas : fail counter 1/3", "auto hostlist (profile 1) : site-1 : fail counter 1/3"),
    ("auto hostlist (profile 1) : fail threshold reached. adding nas to auto hostlist",
     "auto hostlist (profile 1) : fail threshold reached. adding site-1 to auto hostlist"),
    ("auto hostlist (profile 1) : adding nas to \(group)/autohostlist.txt", "auto hostlist (profile 1) : adding site-1 to autohostlist.txt"),
    ("auto hostlist (profile 1) : NOT adding nas", "auto hostlist (profile 1) : NOT adding site-1"),
    ("auto hostlist (profile 1) : rechecking nas to avoid duplicates", "auto hostlist (profile 1) : rechecking site-1 to avoid duplicates"),
    ("resolve_complete: conn in wrong socks_state !!! (nas)", "resolve_complete: conn in wrong socks_state !!! (site-1)"),
    ("bad ip or subnet : nas", "bad ip or subnet : site-1"),
    ("Adding dot to host name at pos 12", "Adding dot to host name at pos 12"),
    ("cannot access hostlist file '\(group)/lists/0F6A1B2C-1111-2222-3333-444455556666.txt'. in-memory content remains unchanged.",
     "cannot access hostlist file '[file]'. in-memory content remains unchanged."),
    ("could not open \(group)/hostlist.txt", "could not open hostlist.txt"),
    ("Sending multisplit part 1 0-1 (len 1) : 16 : .", "Sending multisplit part 1 0-1 (len 1) : [packet bytes removed]"),
    ("Sending multisplit part 2 1-90 (len 89) with OOB : 6E 61 73 2E ... : nas.fail error ...",
     "Sending multisplit part 2 1-90 (len 89) with OOB : [packet bytes removed]"),
    ("+2nd TLS record: 16 03 01 00 04 : ..nas", "+2nd TLS record: [packet bytes removed]"),
    ("[12:01:02] Strategy watch: discord.com, nas stopped opening.", "[12:01:02] Strategy watch: site-1, site-2 stopped opening."),
    ("[12:01:02] Sharing on 192.168.1.20:10808.", "[12:01:02] Sharing on ip-1:port."),
] { expect(one(line), want) }

// The person's own names, without any pattern to find them by
expect(one("Joined Ev Ağı 5.G and home", wifi: ["Ev Ağı 5.G", "Home"]), "Joined wifi-1 and wifi-2")
expect(one("connection on net", wifi: ["on"]), "connection wifi-1 net")
expect(one("open Intranet, intranets my-intranet cdn.intranet/a", sites: ["http://intranet/secret?x=1"]), "open site-1, site-2 site-3 site-4")
expect(one("cdn.discord.com discord.com:443 https://cdn.discord.com/a/b", sites: ["discord.com"]), "site-1 site-2:443 https://site-1")
expect(one("deny for wiki", flags: [["--hostlist-domains=wiki,nas"]]), "deny for site-1")
expect(one("deny for wiki", flags: [["--hostlist-domains", "wiki"]]), "deny for site-1")
expect(one("127.0.0.1:80 10.1.1.1", sites: ["127.0.0.1", "10.1.1.1/32"]), "127.0.0.1:80 ip-1")
expect(one("site-1 is typed", sites: ["site"]), "site-1 is typed")

// In every spelling: the Turkish i changes case in its own way, and people leave accents out
for name in ["Ayşe Yılmaz", "AYŞE YILMAZ", "ayşe yılmaz", "ayse yilmaz", "Ayse YILMAZ", "AYSE YILMAZ"] {
    expect(one("Joined \(name) now", wifi: ["Ayşe Yılmaz"]), "Joined wifi-1 now")
    expect(one("Joined \(name) now", wifi: ["Ayse Yilmaz"]), "Joined wifi-1 now")
}
for name in ["İnci Işık", "inci ışık", "INCI ISIK", "İNCİ IŞIK", "İnci Işık".lowercased()] {
    expect(one("Joined \(name) now", wifi: ["İnci Işık"]), "Joined wifi-1 now")
}
expect(one("Ev Ağı, EV AĞI, ev agi and evin", wifi: ["Ev Ağı", "Ev"]), "wifi-1, wifi-1, wifi-1 and evin")
expect(one("Café CAFE", wifi: ["cafe"]), "wifi-1 wifi-1")
expect(one("yazıcı YAZICI yazici", sites: ["yazıcı"]), "site-1 site-1 site-1")
expect(one("müller.de muller.de", sites: ["müller.de"]), "site-1 site-2")

// Marks in the text itself are not taken for ours
expect(one("a\u{F0000}b example.com"), "ab site-1")

// Strategy flags
let plain = "--filter-tcp=80,443 --tlsrec=sniext+1 --split-pos=1,midsld,endhost-1,-5 --disorder=tls --hostspell=hoSt --oob-data=0x01 --tamper-start=n2 --new --hostpad=1024 --filter-l7=http"
expect(flags(plain), plain)
expect(flags("--split-pos 2 --hostlist-domains nas"), "--split-pos 2 --hostlist-domains site-1")
expect(flags("--hostlist-domains=example.com,nas,10.0.0.1 --ipset-ip=1.2.3.0/24"), "--hostlist-domains=site-1,site-2,ip-1 --ipset-ip=ip-2")
expect(flags("--comment=my bank --split-pos=nas --nas.example=1 --nas word"), "--comment=[removed] [removed] --split-pos=[removed] --[unknown flag] --[unknown flag] [removed]")
expect(flags("--bind-addr=127.0.0.1 --bind-addr=192.168.1.20 --debug=@\(group)/tpws.log --hostlist=\(group)/lists/a.txt"),
       "--bind-addr=127.0.0.1 --bind-addr=ip-1 --debug=tpws.log --hostlist=[file]")
check(flags("--hostlist-domains=" + (0..<50).map { "s\($0).com" }.joined(separator: ",")).hasSuffix("site-8,[42 more]"), "long lists are cut")

// A whole report, with secrets in every place that can hold one
var report = ProblemReport()
report.app = "1.1.0 (2)"; report.tpws = "1e1d1e24c2"; report.hev = "867e1e59dc"
report.system = "26.1.0"; report.device = "iPhone18,1"; report.language = "tr"
report.state = "failed to start"
report.failure = "secret-failure.org sunucusuna \(group)/x.txt ile bağlanılamadı"
report.strategy = .init(flags: ["--split-pos=1,midsld", "--hostlist-domains=secret-flag.com,secretlabel", "--comment=secretnote"])
report.mobileStrategy = .init(builtIn: "split-sni", flags: ["--split-pos=1,midsld"])
report.settings = [("DNS", "Cloudflare"), ("My list", "4 of 5 on")]
report.check = .init(address: "https://secretbox:8443/secretpath?q=secretquery", verdict: "did not open",
                     text: "Sent to another site: secret-block.net", throughBypass: true, date: .now)
report.scan = .init(depth: "quick", end: "finished", sites: 2, tried: 10, planned: 10, blocks: ["dpi", "none"],
                    working: [.init(flags: ["--tlsrec=midsld"], milliseconds: 240)],
                    failures: ["Timed out", "secretscan: Timed out", "Timed out"], date: .now)
report.knownSites = ["secret-list.com", "10.77.0.0/16", "secretscan"]
report.knownWifi = ["Secret Café 5G"]
report.tunnelLog = (0..<40).map { "[12:00:00] old line \($0)" } + [
    "[12:01:00] Starting tpws: --socks --bind-addr=127.0.0.1 --bind-addr=192.168.77.5 --port=10808 --debug=@\(group)/tpws.log --hostlist=\(group)/hostlist.txt --hostlist-domains=secret-flag.com,secretlabel --comment=secretnote --split-pos=1,midsld",
    "[12:01:01] Sharing on 192.168.77.5:10808.",
    "[12:01:02] Joined SECRET CAFE\u{301} 5G.",
    "[12:01:03] Strategy watch: secret-list.com, secretscan stopped opening.",
    "[12:01:04] Tunnel up.",
]
report.tpwsErrors = [
    "Socket fd=9 (partner_fd=8, remote=1) getsockopt SO_ERROR so_error=61 (Connection refused)",
    "auto hostlist (profile 1) : secretlabel : fail counter 2/3",
    "auto hostlist (profile 1) : www.secret-list.com : fail counter 1/3",
    "Sending multisplit part 1 0-40 (len 40) : 73 65 63 72 65 74 : secretbytes.fail",
    "connect (connect_remote): Host is down 10.77.3.4 2a01:77::secret",
    "socks failed to connect (1) errno=65", "socks failed to connect (1) errno=65",
]
let text = report.text()
if CommandLine.arguments.contains("--print") { print(text) }
for secret in ["secret", "10.77", "192.168", "2a01", "café", "cafe", "/private", "0f6a1b2c", "8443", "73 65"] {
    check(!text.lowercased().contains(secret), "\(secret) is in the report:\n\(text)")
}
for kept in ["127.0.0.1", "--split-pos=1,midsld", "built-in split-sni", "tpws.log", "hostlist.txt", "Connection refused",
             "Failed (2x): Timed out", "errno=65 (2x)", "Tunnel up.", "Worked in 240 ms: --tlsrec=midsld"] {
    check(text.contains(kept), "\(kept) is missing:\n\(text)")
}
check(!text.contains("old line 14") && text.contains("old line 15"), "the last 30 tunnel lines")
check(text.count < 8000, "short enough for an issue")

// A long list of sites does not make it slow
report.knownSites += (0..<5000).map { "site\($0).example\($0).org" }
let start = Date.now
_ = report.text()
let seconds = Date.now.timeIntervalSince(start)
check(seconds < 5, "5000 sites took \(seconds) s")

print(failed == 0 ? "report ok (5000 sites: \(Int(seconds * 1000)) ms)" : "\(failed) report checks failed")
exit(failed == 0 ? 0 : 1)
