import Foundation

/// What the tunnel tells the app about the strategy it runs. The extension writes it.
public nonisolated struct TunnelRun: Codable, Equatable, Sendable {
    /// The network it last saw.
    public var network: NetworkKind?
    public var usesMobileStrategy = false
    /// The network changed and the other strategy fits now, but only the app can restart the tunnel.
    public var needsRestart = false

    private static var url: URL { AppGroup.container.appending(path: "tunnel-run.json") }

    public static func load() -> TunnelRun {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(TunnelRun.self, from: $0) } ?? TunnelRun()
    }

    public func save() {
        try? JSONEncoder().encode(self).write(to: Self.url, options: .atomic)
    }
}

extension SharedPrefs {
    public static let mobileStrategyKey = "mobileStrategy"
    public static let wifiOffKey = "wifiWithoutBypass"

    /// The strategy for mobile data; nil: the same as on Wi-Fi.
    public static var mobileStrategy: StrategySelection? {
        AppGroup.defaults.string(forKey: mobileStrategyKey).map(StrategySelection.init(storedID:))
    }

    /// Its flags; nil too when it was deleted.
    public static var mobileArguments: [String]? {
        guard let selection = mobileStrategy else { return nil }
        let custom = CustomStrategy.load()
        if case .custom(let id) = selection, !custom.contains(where: { $0.id == id }) { return nil }
        return ResolvedStrategy(selection, custom: custom).arguments
    }

    /// Wi-Fi networks where "Keep the bypass on" keeps it off.
    public static var wifiOff: [String] { AppGroup.defaults.stringArray(forKey: wifiOffKey) ?? [] }
}
