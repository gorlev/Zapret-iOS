import Foundation
import NetworkExtension
import Observation
import UserNotifications

/// The app's side of the strategy watch, which runs in the tunnel extension:
/// its settings, what it found, and Find a Strategy for a tapped notification.
@Observable
final class WatchStore {
    static let shared = WatchStore()

    /// Find a Strategy with these sites filled in.
    struct FinderRequest: Identifiable {
        let id = UUID()
        let sites: String
    }

    private(set) var settings = WatchSettings.load()
    private(set) var record = StrategyWatch.Record.load()
    /// iOS does not let Zapret post notifications.
    private(set) var isDenied = false
    var finder: FinderRequest?

    @ObservationIgnored private let taps = NotificationTaps()
    /// Screenshots (debug builds only): sample data that is never saved.
    @ObservationIgnored private var isSample = false

    private init() {
        #if DEBUG
        // ZAPRET_WATCH_SAMPLE=stopped shows the banner, since the VPN cannot run in the simulator.
        if ProcessInfo.processInfo.environment["ZAPRET_WATCH_SAMPLE"] == "stopped" {
            isSample = true
            settings = WatchSettings(isEnabled: true, sites: ["discord.com"])
            record.outage = .init(sites: ["discord.com"], since: .now)
            record.lastCheck = .now.addingTimeInterval(-240)
        }
        #endif
    }

    /// Must run before the app has launched, or the tap that opened it is lost.
    func receiveTaps() { UNUserNotificationCenter.current().delegate = taps }

    func openFinder(for sites: [String]) {
        guard !sites.isEmpty else { return }
        finder = FinderRequest(sites: sites.joined(separator: " "))
    }

    // MARK: - What it found

    /// Reads what the extension wrote since the last time.
    func refresh() {
        guard !isSample else { return }
        let new = StrategyWatch.Record.load()
        if new != record { record = new }
    }

    /// The outage to show: not dismissed, not over, and from the strategy in use.
    func outage(_ model: AppModel) -> StrategyWatch.Outage? {
        guard settings.isEnabled, let outage = record.outage, outage.since != settings.dismissed else { return nil }
        guard isSample || record.strategy == (model.mobileStrategyInUse ?? model.activeStrategy).arguments.joined(separator: " ") else { return nil }
        let openedSince = Set(settings.opened.filter { $0.date > outage.since }.map(\.host))
        return outage.sites.allSatisfy(openedSince.contains) ? nil : outage
    }

    func dismiss() { change { $0.dismissed = record.outage?.since } }

    // MARK: - Settings

    func setEnabled(_ on: Bool) {
        change { $0.isEnabled = on }
        tellExtension()
        guard on, !isSample else { return }
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            await refreshPermission()
        }
    }

    func refreshPermission() async {
        isDenied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
    }

    /// Keeps at most two sites. Returns the text to show in the field.
    func setTyped(_ text: String, model: AppModel) -> String {
        let hosts = Array(FinderProbe.urls(from: text).compactMap(Self.host(of:)).prefix(StrategyWatch.maxSites))
        if hosts != settings.typed {
            change { $0.typed = hosts }
            refreshSites(model)
            tellExtension()
        }
        return hosts.joined(separator: " ")
    }

    /// Check a site on Overview got an answer.
    func siteOpened(_ address: String, model: AppModel) {
        guard model.state == .running, let host = FinderProbe.url(from: address).flatMap(Self.host(of:)) else { return }
        change { settings in
            settings.opened.removeAll { $0.host == host }
            settings.opened.insert(.init(host: host, date: .now), at: 0)
            settings.opened = Array(settings.opened.prefix(5))
        }
        refreshSites(model)
    }

    /// Chooses the watched sites again after a setting or a list changed.
    func refreshSites(_ model: AppModel) {
        let listed = model.includeSites.filter { $0.isEnabled && !$0.isAddress }.map(\.domain)
        let sites = StrategyWatch.sites(typed: settings.typed, opened: settings.opened.map(\.host), listed: listed) {
            Self.covers($0, model)
        }
        if sites != settings.sites { change { $0.sites = sites } }
    }

    private func change(_ edit: (inout WatchSettings) -> Void) {
        edit(&settings)
        if !isSample { settings.save() }
    }

    /// The running extension plans its checks anew; a stopped one reads the file when it starts.
    private func tellExtension() {
        guard !isSample else { return }
        Task {
            let managers = try? await NETunnelProviderManager.loadAllFromPreferences()
            guard let session = managers?.first?.connection as? NETunnelProviderSession, session.status == .connected else { return }
            try? session.sendProviderMessage(WatchNotice.settingsChanged)
        }
    }

    // MARK: - Hosts

    /// Checks use HTTPS on its usual port, so only such an address can be watched.
    private static func host(of url: URL) -> String? {
        guard url.scheme?.lowercased() == "https", url.port == nil || url.port == 443, let host = url.host?.lowercased(),
              Domains.normalize(host) != nil, !IPRanges.isAddress(host) else { return nil }
        return host
    }

    private static func covers(_ host: String, _ model: AppModel) -> Bool {
        func contains(_ name: String, excluded: Bool) -> Bool {
            if model.sites.contains(where: { $0.isEnabled && $0.isExcluded == excluded && $0.domain == name }) { return true }
            if !excluded, model.lists.autoHostlist, model.lists.autoSites.contains(name) { return true }
            // One name per line. The files are big, so they are searched, not read into lists.
            let line = Data("\n\(name)\n".utf8), first = line.dropFirst()
            return model.lists.subscriptions(excluded: excluded).contains { list in
                guard list.isEnabled, list.kind == .domains,
                      let file = try? Data(contentsOf: list.fileURL, options: .mappedIfSafe) else { return false }
                return file.starts(with: first) || file.range(of: line) != nil
            }
        }
        return StrategyWatch.covers(host, allSites: model.scope == .allSites, isListed: { contains($0, excluded: false) },
                                    isExcluded: { contains($0, excluded: true) })
    }
}

/// A tapped notification opens Find a Strategy; one that arrives while the app
/// is open shows as usual.
private final class NotificationTaps: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let content = response.notification.request.content
        let isTap = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        if isTap, let sites = content.userInfo[WatchNotice.sitesKey] as? [String] {
            Task { @MainActor in WatchStore.shared.openFinder(for: sites) }
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        Task { @MainActor in WatchStore.shared.refresh() }
        completionHandler([.banner, .list])
    }
}
