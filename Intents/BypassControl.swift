import Foundation
import NetworkExtension

/// Turns the bypass on and off without the app's screens: the App Intents, the
/// Control Center control and the widget all go through here. It loads the saved
/// VPN configuration and calls start or stop. It needs the last run's TunnelConfig
/// in the App Group; before the first run there is none and the app must open once.
@MainActor
enum BypassControl {
    enum Failure: LocalizedError {
        case needsSetup
        case failed(String)

        var errorDescription: String? {
            switch self {
            case .needsSetup: String(localized: "Open Zapret and turn the bypass on once first.")
            case .failed(let message): message
            }
        }
    }

    /// The saved Zapret VPN configuration, or nil before the first start.
    static func loadManager() async -> NETunnelProviderManager? {
        let all = (try? await NETunnelProviderManager.loadAllFromPreferences()) ?? []
        return all.first { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == AppGroup.tunnelBundleID }
    }

    static func isOn(_ manager: NETunnelProviderManager?) -> Bool {
        switch manager?.connection.status {
        case .connected, .connecting, .reasserting: true
        default: false
        }
    }

    /// Whether the bypass is on or starting right now.
    static func isOn() async -> Bool { isOn(await loadManager()) }

    static func start() async throws {
        guard let manager = await loadManager(), FileManager.default.fileExists(atPath: AppGroup.configURL.path) else {
            throw Failure.needsSetup
        }
        forgetScan()
        if isOn(manager) { return }
        do {
            // The settings may have changed since the last start.
            var config = try TunnelConfig.load()
            config.verbose = SharedPrefs.verboseLog
            config.shareOnNetwork = SharedPrefs.shareOnNetwork
            config.cellularStrategy = SharedPrefs.mobileArguments
            config.allowUDP = SharedPrefs.allowUDP
            try config.save()
            configureOnDemand(manager)
            manager.isEnabled = true
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
            try manager.connection.startVPNTunnel()
        } catch {
            throw Failure.failed(error.localizedDescription)
        }
    }

    /// Stops the bypass. With "Keep the bypass on", iOS would reconnect right away,
    /// so the on-demand rule goes off first and comes back at the next start.
    static func stop(_ known: NETunnelProviderManager? = nil) async {
        let found = await loadManager()
        guard let manager = known ?? found else { return }
        forgetScan()
        await disarmOnDemand(manager)
        manager.connection.stopVPNTunnel()
    }

    /// "scanWasOn" lets the app put the switch back after a Find a Strategy scan
    /// it was closed in. The person used the switch since then, so theirs counts.
    private static func forgetScan() {
        AppGroup.defaults.removeObject(forKey: "scanWasOn")
    }

    /// Turns the "Keep the bypass on" rule off, so iOS does not reconnect a tunnel
    /// that is stopped on purpose. Reads the saved configuration first: Settings,
    /// the widget, and Shortcuts change it through their own copies.
    static func disarmOnDemand(_ manager: NETunnelProviderManager) async {
        try? await manager.loadFromPreferences()
        guard manager.isOnDemandEnabled else { return }
        manager.isOnDemandEnabled = false
        try? await manager.saveToPreferences()
        try? await manager.loadFromPreferences()
    }

    /// The "Keep the bypass on" rule: connect on any network, except the
    /// Wi-Fi networks without the bypass. It is armed only while
    /// the bypass runs, so turning it on in Settings does not start the bypass.
    static func configureOnDemand(_ manager: NETunnelProviderManager) {
        let rule = NEOnDemandRuleConnect()
        rule.interfaceTypeMatch = .any
        manager.onDemandRules = [rule]
        let names = SharedPrefs.wifiOff
        if !names.isEmpty {
            // The first rule that matches counts. An empty list of names would match every Wi-Fi.
            let off = NEOnDemandRuleDisconnect()
            off.interfaceTypeMatch = .wiFi
            off.ssidMatch = names
            manager.onDemandRules = [off, rule]
        }
        manager.isOnDemandEnabled = SharedPrefs.keepOn
    }

    /// "Keep the bypass on" changed in Settings.
    static func keepOnChanged() async {
        guard let manager = await loadManager() else { return }
        configureOnDemand(manager)
        manager.isOnDemandEnabled = SharedPrefs.keepOn && isOn(manager)
        try? await manager.saveToPreferences()
    }

    /// The Wi-Fi networks without the bypass changed. The rule stays armed or not:
    /// on such a network the bypass is off, but comes back on the next one.
    static func wifiOffChanged() async {
        guard let manager = await loadManager() else { return }
        let armed = manager.isOnDemandEnabled
        configureOnDemand(manager)
        manager.isOnDemandEnabled = armed && SharedPrefs.keepOn
        try? await manager.saveToPreferences()
    }
}
