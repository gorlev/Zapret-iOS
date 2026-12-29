// Reading GitHub's "latest release" answer (UpdateCheck). Run with tools/check-update.sh.
import Foundation

func answer(_ tag: String, extra: String = "") -> Data {
    Data(#"{"tag_name":"\#(tag)","html_url":"https://example.com/evil"\#(extra)}"#.utf8)
}
func outcome(_ status: Int, _ data: Data, _ current: String = "1.0.0") -> UpdateOutcome {
    UpdateCheck.outcome(status: status, data: data, current: current)
}

precondition(AppVersion("1.9.0")! < AppVersion("v1.10")!)
precondition(AppVersion("1.0") == AppVersion("v1.0.0"))
precondition(AppVersion("2")! > AppVersion("1.99.99")!)
for text in ["", "v", "1.", "1..2", "1.2-beta", "1.2.3.4.5", "../1", "1/2", "latest"] { precondition(AppVersion(text) == nil, "\(text)") }

let url = URL(string: "https://github.com/gorlev/Zapret-iOS/releases/tag/v1.1.0")!
precondition(outcome(200, answer("v1.1.0")) == .available(UpdateRelease(version: "1.1.0", url: url)))
precondition(UpdateCheck.isAllowed(url) && url.lastPathComponent == "v1.1.0")
precondition(outcome(200, answer("v1.0.0")) == .upToDate)
precondition(outcome(200, answer("v0.9")) == .upToDate)
precondition(outcome(200, answer("v2.0", extra: #","prerelease":true"#)) == .upToDate)

precondition(outcome(404, Data()) == .failed(.noRelease))
precondition(outcome(403, Data()) == .failed(.rateLimited))
precondition(outcome(429, Data()) == .failed(.rateLimited))
precondition(outcome(500, Data()) == .failed(.server(500)))
precondition(outcome(200, Data("<html>".utf8)) == .failed(.unreadable))
precondition(outcome(200, answer("v1.1/../../x")) == .failed(.unreadable))

for text in ["http://github.com/gorlev/Zapret-iOS/releases", "https://github.com/other/Zapret-iOS/x",
             "https://github.com.evil.test/gorlev/Zapret-iOS/x", "https://a@github.com/gorlev/Zapret-iOS/x",
             "https://github.com/gorlev/Zapret-iOS/../../other", "file:///gorlev/Zapret-iOS/x"] {
    precondition(!UpdateCheck.isAllowed(URL(string: text)!), "\(text)")
}

let now = Date.now
func due(_ answered: TimeInterval?, _ tried: TimeInterval?) -> Bool {
    UpdateCheck.isDue(lastAnswer: answered.map { now - $0 }, lastTry: tried.map { now - $0 }, now: now)
}
precondition(due(nil, nil) && due(25 * 3600, 25 * 3600) && due(-3600 * 48, nil))
precondition(!due(23 * 3600, 23 * 3600) && !due(nil, 60) && due(nil, 2 * 3600))
print("update ok")
