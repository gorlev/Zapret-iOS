import Foundation

nonisolated extension AppGroup {
    /// What the app tells the strategy watch.
    static var watchSettingsURL: URL { container.appending(path: "watch-settings.json") }
    /// What the strategy watch in the tunnel extension found.
    static var watchRecordURL: URL { container.appending(path: "watch-record.json") }
}

/// The strategy watch's settings. Only the app writes them; the extension reads
/// them before each check, so most changes need no restart.
nonisolated struct WatchSettings: Codable, Equatable, Sendable {
    /// A site the person's own check opened through the bypass.
    struct Opened: Codable, Equatable, Sendable {
        var host: String
        var date: Date
    }

    /// Off until the person asks: checks open sites in the background.
    var isEnabled = false
    /// The sites typed in Settings.
    var typed: [String] = []
    /// Newest first.
    var opened: [Opened] = []
    /// The sites to watch now, chosen from the ones above and My list.
    var sites: [String] = []
    /// `Outage.since` of the outage whose banner was dismissed.
    var dismissed: Date?

    static func load() -> WatchSettings {
        (try? JSONDecoder().decode(WatchSettings.self, from: Data(contentsOf: AppGroup.watchSettingsURL))) ?? WatchSettings()
    }

    func save() { try? JSONEncoder().encode(self).write(to: AppGroup.watchSettingsURL, options: .atomic) }
}

/// Only the extension writes the record.
nonisolated extension StrategyWatch.Record {
    static func load() -> Self {
        (try? JSONDecoder().decode(Self.self, from: Data(contentsOf: AppGroup.watchRecordURL))) ?? Self()
    }

    func save() { try? JSONEncoder().encode(self).write(to: AppGroup.watchRecordURL, options: .atomic) }
}

/// The names both sides use for the notification and the app's message.
nonisolated enum WatchNotice {
    /// One notification at a time: a new one replaces it.
    static let id = "strategy-watch"
    static let sitesKey = "sites"
    /// Sent to the extension when the switch or the typed sites changed.
    static let settingsChanged = Data("watch-settings".utf8)
}
