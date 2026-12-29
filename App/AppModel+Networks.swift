import Foundation
import Observation
import UIKit

/// The Networks settings: the mobile data strategy, and the Wi-Fi networks
/// without the bypass.
@Observable
final class NetworkChoices {
    /// The strategy on mobile data; nil: the same as on Wi-Fi.
    var mobileStrategy: StrategySelection? {
        didSet {
            guard mobileStrategy != oldValue else { return }
            AppGroup.defaults.set(mobileStrategy?.storedID, forKey: SharedPrefs.mobileStrategyKey)
            onChange?()
        }
    }
    /// Wi-Fi names, in the order they were added.
    var wifiOff: [String] {
        didSet {
            guard wifiOff != oldValue else { return }
            AppGroup.defaults.set(wifiOff, forKey: SharedPrefs.wifiOffKey)
            // One after the other: iOS refuses a save based on an older copy.
            saving = Task { [saving] in
                await saving?.value
                await BypassControl.wifiOffChanged()
            }
        }
    }
    /// What the running tunnel says about its strategy.
    fileprivate(set) var run = TunnelRun.load()
    fileprivate var isRestarting = false
    /// The mobile data strategy changed.
    var onChange: (() -> Void)?
    private var saving: Task<Void, Never>?

    init() {
        mobileStrategy = SharedPrefs.mobileStrategy
        wifiOff = SharedPrefs.wifiOff
    }
}

extension AppModel {
    /// The mobile data strategy while the tunnel runs it, else nil.
    var mobileStrategyInUse: ResolvedStrategy? {
        guard state == .running, networks.run.usesMobileStrategy, let selection = networks.mobileStrategy else { return nil }
        return ResolvedStrategy(selection, custom: customStrategies)
    }

    /// Reads what the tunnel says, every second while it runs. When the network
    /// changed and iOS does not restart the tunnel by itself, do it here.
    func followNetwork() {
        let run = TunnelRun.load()
        if run != networks.run { networks.run = run }
        guard run.needsRestart, state == .running, !networks.isRestarting,
              UIApplication.shared.applicationState == .active else { return }
        networks.isRestarting = true
        // Leaving the app halfway must not leave the bypass off.
        let task = UIApplication.shared.beginBackgroundTask()
        restartIfRunning()
        Task {
            let deadline = ContinuousClock.now + .seconds(20)
            repeat { try? await Task.sleep(for: .milliseconds(500)) }
            while ContinuousClock.now < deadline && (state != .running || TunnelRun.load().needsRestart)
            networks.isRestarting = false
            UIApplication.shared.endBackgroundTask(task)
        }
    }
}
