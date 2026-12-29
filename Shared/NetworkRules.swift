import Foundation

/// The kinds of network a strategy can be chosen for.
public nonisolated enum NetworkKind: String, Codable, Sendable {
    case mobile
    /// Wi-Fi, or a cable.
    case wifi

    /// What one network interface is.
    public enum Interface: Sendable {
        case cellular, wifi, wired
        /// The tunnel itself, loopback, and anything else that is not a network.
        case other
    }

    /// The network that carries the traffic below the tunnel: the first real
    /// interface, since iOS lists the preferred one first. nil without internet.
    public init?(isConnected: Bool, interfaces: [Interface]) {
        guard isConnected, let first = interfaces.first(where: { $0 != .other }) else { return nil }
        self = first == .cellular ? .mobile : .wifi
    }

    /// Whether the mobile data strategy applies: there is one, it differs from
    /// the other one, and the network is mobile.
    public func usesMobileStrategy(_ mobile: [String]?, insteadOf strategy: [String]) -> Bool {
        guard let mobile, mobile != strategy else { return false }
        return self == .mobile
    }
}

/// Follows the network while the tunnel runs, and says when the strategy it
/// started with no longer fits. Only used when the two strategies differ.
///
/// tpws can start only once per process, so a new strategy needs a new tunnel.
/// The tunnel may end itself only when iOS starts it again ("Keep the bypass
/// on"); otherwise it goes on as it is, and the app restarts it.
public nonisolated struct NetworkWatch: Sendable {
    /// Seconds a new network must last before anything happens.
    public static let settleTime = 3.0

    public enum Step: Equatable, Sendable { case nothing, startTimer, stopTimer, fitsAgain }
    public enum Action: Equatable, Sendable { case nothing, endTunnel, tellApp }

    private enum State { case fits, settling, waitingForApp }
    private let startedOn: NetworkKind
    private var state = State.fits

    public init(startedOn: NetworkKind) { self.startedOn = startedOn }

    /// The network now; nil without internet, which is not another network.
    public mutating func saw(_ kind: NetworkKind?) -> Step {
        switch state {
        case .fits:
            guard let kind, kind != startedOn else { return .nothing }
            state = .settling
            return .startTimer
        case .settling:
            guard kind == nil || kind == startedOn else { return .nothing }
            state = .fits
            return .stopTimer
        case .waitingForApp:
            guard kind == startedOn else { return .nothing }
            state = .fits
            return .fitsAgain
        }
    }

    /// The new network lasted `settleTime`.
    public mutating func settled(iOSRestarts: Bool) -> Action {
        guard state == .settling else { return .nothing }
        state = .waitingForApp
        return iOSRestarts ? .endTunnel : .tellApp
    }
}

/// Wi-Fi names the person types for "Wi-Fi without the bypass".
public nonisolated enum WiFiNames {
    /// The longest name Wi-Fi allows, in bytes.
    static let maxBytes = 32

    /// The name without spaces around it; nil when it cannot be a Wi-Fi name.
    public static func clean(_ text: String) -> String? {
        let name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.utf8.count <= maxBytes, !name.contains(where: \.isNewline) else { return nil }
        return name
    }

    /// The list with the name at its end; nil when there is nothing to add.
    /// Wi-Fi names differ by upper and lower case, so those stay apart.
    public static func adding(_ text: String, to names: [String]) -> [String]? {
        guard let name = clean(text), !names.contains(name) else { return nil }
        return names + [name]
    }
}
