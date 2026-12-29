import Foundation

/// A release version such as "1.2.0". A leading "v" is allowed; anything
/// else that is not dot-separated numbers is refused.
nonisolated struct AppVersion: Comparable, Sendable {
    private let parts: [Int]

    init?(_ text: String) {
        var s = Substring(text)
        if s.hasPrefix("v") { s = s.dropFirst() }
        let pieces = s.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...4).contains(pieces.count),
              pieces.allSatisfy({ (1...6).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else { return nil }
        var numbers = pieces.compactMap { Int($0) }
        // "1.2" and "1.2.0" are the same version.
        while numbers.last == 0 { numbers.removeLast() }
        parts = numbers
    }

    static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// A newer version and the page that offers it.
nonisolated struct UpdateRelease: Equatable, Sendable {
    /// Without the "v" of the tag.
    let version: String
    let url: URL
}

nonisolated enum UpdateFailure: Equatable, Sendable {
    /// The request got no answer.
    case offline
    /// No release is published (404).
    case noRelease
    case rateLimited
    case server(Int)
    case unreadable
}

nonisolated enum UpdateOutcome: Equatable, Sendable {
    case available(UpdateRelease)
    case upToDate
    case failed(UpdateFailure)
}

/// Reading GitHub's answer, as in ZapretMac.
nonisolated enum UpdateCheck {
    static let latestURL = URL(string: "https://api.github.com/repos/gorlev/Zapret-iOS/releases/latest")!

    /// The release page for a tag, built here so no address from the answer is opened.
    static func pageURL(tag: String) -> URL? {
        guard AppVersion(tag) != nil else { return nil }
        return URL(string: "https://github.com/gorlev/Zapret-iOS/releases/tag/\(tag)")
    }

    /// Only https pages of this project are opened.
    static func isAllowed(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "github.com" && url.port == nil
            && url.user == nil && url.password == nil
            && url.path.hasPrefix("/gorlev/Zapret-iOS/") && !url.pathComponents.contains("..")
    }

    /// The release a tag names, if it is newer than the installed version.
    static func newer(tag: String, than current: String) -> UpdateRelease? {
        guard let latest = AppVersion(tag), let installed = AppVersion(current), installed < latest,
              let url = pageURL(tag: tag) else { return nil }
        return UpdateRelease(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, url: url)
    }

    /// Reads GitHub's answer to "the latest release".
    static func outcome(status: Int, data: Data, current: String) -> UpdateOutcome {
        switch status {
        case 200: break
        case 404: return .failed(.noRelease)
        case 403, 429: return .failed(.rateLimited)
        default: return .failed(.server(status))
        }
        struct Answer: Decodable {
            let tag_name: String
            let draft: Bool?
            let prerelease: Bool?
        }
        guard data.count <= 1 << 20, let answer = try? JSONDecoder().decode(Answer.self, from: data),
              AppVersion(answer.tag_name) != nil, AppVersion(current) != nil else { return .failed(.unreadable) }
        guard answer.draft != true, answer.prerelease != true,
              let release = newer(tag: answer.tag_name, than: current) else { return .upToDate }
        return .available(release)
    }

    /// Whether the automatic check may run: once a day. A try that got no
    /// answer is repeated no sooner than an hour later. A time in the future
    /// (the clock was set back) does not count.
    static func isDue(lastAnswer: Date?, lastTry: Date?, now: Date = .now) -> Bool {
        func within(_ date: Date?, _ seconds: TimeInterval) -> Bool {
            date.map { (0..<seconds).contains(now.timeIntervalSince($0)) } ?? false
        }
        return !within(lastAnswer, 24 * 60 * 60) && !within(lastTry, 60 * 60)
    }
}
