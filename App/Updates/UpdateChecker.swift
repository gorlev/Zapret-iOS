import Foundation
import Observation

/// A plain GET with nothing about this iPhone or the person: no cookies, a
/// fixed User-Agent, and a fixed language.
nonisolated private func latestRelease() async throws -> (status: Int, data: Data) {
    var request = URLRequest(url: UpdateCheck.latestURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
    request.setValue("Zapret", forHTTPHeaderField: "User-Agent")
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("en", forHTTPHeaderField: "Accept-Language")
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
}

/// Looks for a newer version. It only says so: nothing is downloaded or installed.
@Observable
final class UpdateChecker {
    static let shared = UpdateChecker()
    static let automaticKey = "updates.automatic"
    private static let answeredKey = "updates.lastAnswer"
    private static let triedKey = "updates.lastTry"
    private static let latestKey = "updates.latestTag"

    /// The newer version found by the last check that got an answer.
    private(set) var available: UpdateRelease?
    private(set) var isChecking = false
    /// What the last Check Now said.
    private(set) var answer: UpdateOutcome?
    let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    @ObservationIgnored private let defaults = UserDefaults.standard

    private init() {
        // Remembered, so the link is still there when the app opens again the same day.
        available = defaults.string(forKey: Self.latestKey).flatMap { UpdateCheck.newer(tag: $0, than: currentVersion) }
    }

    func checkNow() async {
        answer = nil
        answer = await check()
    }

    /// The automatic check, when the app comes to the front: only with the setting on.
    func checkIfDue() async {
        guard defaults.object(forKey: Self.automaticKey) as? Bool ?? true, !isChecking,
              UpdateCheck.isDue(lastAnswer: defaults.object(forKey: Self.answeredKey) as? Date,
                                lastTry: defaults.object(forKey: Self.triedKey) as? Date) else { return }
        _ = await check()
    }

    private func check() async -> UpdateOutcome {
        isChecking = true
        defer { isChecking = false }
        defaults.set(Date.now, forKey: Self.triedKey)
        let outcome: UpdateOutcome
        do {
            let reply = try await latestRelease()
            defaults.set(Date.now, forKey: Self.answeredKey)
            outcome = UpdateCheck.outcome(status: reply.status, data: reply.data, current: currentVersion)
        } catch {
            return .failed(.offline)
        }
        switch outcome {
        case .available(let release):
            available = release
            defaults.set(release.url.lastPathComponent, forKey: Self.latestKey)
        case .upToDate, .failed(.noRelease):
            available = nil
            defaults.removeObject(forKey: Self.latestKey)
        case .failed:
            break
        }
        return outcome
    }
}
