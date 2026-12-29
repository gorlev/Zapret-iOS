import AppIntents
import NetworkExtension
import WidgetKit

// Choosing a strategy and asking for the status from Shortcuts and Siri. These
// are only in the app, so they run in its process and an open app hears them.

extension Notification.Name {
    /// A shortcut saved another strategy.
    static let strategyChosenOutside = Notification.Name("strategyChosenOutside")
}

extension AppModel {
    /// Shows a strategy a shortcut chose. The shortcut saved it and restarts the
    /// bypass itself, so nothing is saved or restarted here.
    func adoptStoredStrategy() {
        presetID = AppGroup.defaults.string(forKey: "presetID") ?? Preset.defaultID
    }
}

extension BypassControl {
    /// Find a Strategy is running: it restarts the tunnel itself and applies the choice when it ends.
    static var isScanning = false

    /// Saves the chosen strategy for the app and the next start, and restarts a running bypass with it.
    static func choose(_ selection: StrategySelection) async throws {
        let strategy = ResolvedStrategy(selection, custom: CustomStrategy.load())
        AppGroup.defaults.set(selection.storedID, forKey: "presetID")
        // At once, so an open app does not save its old choice back.
        NotificationCenter.default.post(name: .strategyChosenOutside, object: nil)
        AppGroup.defaults.set(strategy.name, forKey: "strategyName")
        var changed = false
        if var config = try? TunnelConfig.load(), config.strategy != strategy.arguments {
            config.strategy = strategy.arguments
            try config.save()
            changed = true
        }
        WidgetCenter.shared.reloadAllTimelines()
        ControlCenter.shared.reloadAllControls()
        guard changed, !isScanning, let manager = await loadManager(), isOn(manager) else { return }
        await disarmOnDemand(manager)
        manager.connection.stopVPNTunnel()
        // In its own task, so a cancelled shortcut does not leave the bypass off.
        try await Task {
            // tpws starts once per extension process: the start needs a full stop first.
            let deadline = ContinuousClock.now + .seconds(8)
            while ContinuousClock.now < deadline, ![.disconnected, .invalid].contains(manager.connection.status) {
                try await Task.sleep(for: .milliseconds(100))
            }
            try await Task.sleep(for: .seconds(1))
            try await start()
        }.value
    }
}

// `nonisolated` does not go with @Parameter, so the static parts say it themselves.
struct SetStrategyIntent: AppIntent {
    nonisolated static let title: LocalizedStringResource = "Set Strategy"
    nonisolated static let description = IntentDescription("Chooses the strategy Zapret uses. A running bypass restarts with it.")

    @Parameter(title: "Strategy")
    var strategy: StrategyEntity

    nonisolated static var parameterSummary: some ParameterSummary { Summary("Use the strategy \(\.$strategy)") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await BypassControl.choose(StrategySelection(storedID: strategy.id))
        return .result(dialog: "Zapret now uses \(strategy.name).")
    }
}

struct GetBypassStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Bypass Status"
    static let description = IntentDescription("Returns whether the bypass is on.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> & ProvidesDialog {
        let on = await BypassControl.isOn()
        return .result(value: on, dialog: on ? "Bypass is on." : "Bypass is off.")
    }
}

/// A built-in strategy or one of the person's own.
nonisolated struct StrategyEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Strategy"
    static let defaultQuery = StrategyQuery()

    /// As stored: a preset id or "custom:<UUID>".
    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation {
        // Already translated, or the person's own words.
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: name))
    }
}

nonisolated struct StrategyQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [StrategyEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    @MainActor func entities(matching string: String) async throws -> [StrategyEntity] {
        try await suggestedEntities().filter { $0.name.localizedStandardContains(string) }
    }

    @MainActor func suggestedEntities() async throws -> [StrategyEntity] {
        Preset.all.map { StrategyEntity(id: $0.id, name: $0.name) }
            + CustomStrategy.load().map { StrategyEntity(id: $0.selection.storedID, name: $0.name) }
    }
}
