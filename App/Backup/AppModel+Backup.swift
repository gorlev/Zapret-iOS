import Foundation

/// How an imported backup joins what is already there.
enum ImportMode {
    /// Settings stay; strategies, sites, and lists not here yet are added.
    case add
    /// Settings and lists become the file's.
    case replace
}

extension AppModel {
    /// The app's data as a backup. Downloaded lists are not part of it.
    func makeBackup() -> Backup {
        let choice = switch selection {
        case .preset(let id): "preset:\(id)"
        case .custom: selection.storedID
        }
        return Backup(
            settings: .init(strategy: choice, scope: scope, dns: dns, verboseLog: AppPrefs.shared.verboseLog,
                            autoHostlist: lists.autoHostlist, accent: ThemeStore.shared.themeID,
                            finderSites: UserDefaults.standard.string(forKey: "finderSites")),
            strategies: customStrategies.map { .init(id: $0.id, name: $0.name, commandLine: $0.commandLine) },
            sites: sites.map { .init(domain: $0.domain, excluded: $0.isExcluded, enabled: $0.isEnabled) },
            subscriptions: lists.subscriptions.map {
                .init(url: $0.url, name: $0.name, kind: $0.kind.rawValue, excluded: $0.isExcluded, enabled: $0.isEnabled)
            })
    }

    /// Applies a backup that `Backup.read` accepted. A running tunnel restarts
    /// once, after the new subscriptions were downloaded.
    func apply(_ backup: Backup, mode: ImportMode) {
        let replacing = mode == .replace
        restartHolds += 1
        // An Undo from before would bring back items into the new lists.
        lists.undo = nil

        let now = Date.now
        customStrategies = Backup.merge(
            customStrategies,
            backup.strategies.enumerated().map { index, item in
                CustomStrategy(id: item.id, name: item.name, commandLine: item.commandLine,
                               createdAt: now.addingTimeInterval(Double(index) / 1000))
            },
            replacing: replacing, key: \.id) { old, new in
                old.name = new.name
                old.commandLine = new.commandLine
            }
        sites = Backup.merge(
            sites,
            backup.sites.map { SiteEntry(domain: $0.domain, isEnabled: $0.enabled, isExcluded: $0.excluded) },
            replacing: replacing, key: \.id) { old, new in old.isEnabled = new.isEnabled }

        let before = lists.subscriptions
        var merged = Backup.merge(
            before,
            backup.subscriptions.map {
                ListSubscription(url: $0.url, name: $0.name, isExcluded: $0.excluded, isEnabled: $0.enabled,
                                 kind: ListKind(rawValue: $0.kind) ?? .domains)
            },
            replacing: replacing, key: { "\($0.isExcluded) \($0.kind.rawValue) \($0.url)" }) { old, new in
                old.name = new.name
                old.isEnabled = new.isEnabled
            }
        // Lists from a file or a plain http address are never in a backup, so they stay.
        if replacing {
            let kept = Set(merged.map(\.uuid))
            merged += before.filter { !kept.contains($0.uuid) && !$0.url.lowercased().hasPrefix("https:") }
        }
        lists.subscriptions = merged

        if replacing { apply(backup.settings) }

        // The file holds the lists' addresses, not their contents.
        let old = Set(before.map(\.uuid))
        let downloads = merged.filter { !old.contains($0.uuid) }.map { list in Task { await lists.update(list.uuid) } }
        guard !downloads.isEmpty else { return finishImport() }
        Task {
            for download in downloads { await download.value }
            finishImport()
        }
    }

    private func apply(_ settings: Backup.Settings) {
        // A deleted custom strategy must not stay chosen.
        if case .custom(let id) = selection, !customStrategies.contains(where: { $0.id == id }) { choose(.default) }
        if case .custom(let id) = networks.mobileStrategy, !customStrategies.contains(where: { $0.id == id }) {
            networks.mobileStrategy = nil
        }
        if let choice = settings.strategy {
            choose(StrategySelection(storedID: choice.hasPrefix("preset:") ? String(choice.dropFirst(7)) : choice))
        }
        if let value = settings.scope { scope = value }
        if let value = settings.dns { dns = value }
        if let value = settings.verboseLog { AppPrefs.shared.verboseLog = value }
        if let value = settings.autoHostlist { lists.autoHostlist = value }
        if let value = settings.accent { ThemeStore.shared.themeID = value }
        if let value = settings.finderSites { UserDefaults.standard.set(value, forKey: "finderSites") }
    }

    private func finishImport() {
        restartHolds -= 1
        restartIfRunning()
    }
}
