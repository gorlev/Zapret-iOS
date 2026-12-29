import UIKit

/// What a Find a Strategy scan needs from iOS while it runs. The screen stays
/// on. If Zapret goes to the background anyway, iOS is asked for a little more
/// time: the current try ends and the person's strategy is put back.
final class ScanGuard {
    /// Zapret left the screen: the scan ends after the current try.
    private(set) var isLeaving = false
    private var cancel: () -> Void = {}
    private var observers: [NSObjectProtocol] = []
    private var background = UIBackgroundTaskIdentifier.invalid
    private var cutOff: Task<Void, Never>?

    /// `cancel` ends a try that takes too long in the background.
    func begin(cancel: @escaping () -> Void) {
        end()
        self.cancel = cancel
        UIApplication.shared.isIdleTimerDisabled = true
        observers = [
            observe(UIApplication.didEnterBackgroundNotification) { $0.leave() },
            observe(UIApplication.willEnterForegroundNotification) { $0.comeBack() },
        ]
    }

    /// The screen may lock again; a restore still running keeps its time.
    func allowSleep() {
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// The scan is over and the strategy is back.
    func end() {
        allowSleep()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        isLeaving = false
        cutOff?.cancel()
        endBackgroundTime()
    }

    private func observe(_ name: Notification.Name,
                         _ action: @escaping @MainActor @Sendable (ScanGuard) -> Void) -> NSObjectProtocol {
        NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
    }

    private func leave() {
        isLeaving = true
        endBackgroundTime()
        background = UIApplication.shared.beginBackgroundTask(withName: "Find a Strategy") { [weak self] in
            self?.cancel()
            self?.endBackgroundTime()
        }
        cutOff = Task { [weak self] in
            // iOS gives about 30 seconds; putting the strategy back needs the rest.
            try? await Task.sleep(for: .seconds(12))
            if !Task.isCancelled { self?.cancel() }
        }
    }

    /// Back before the current try ended: the scan goes on.
    private func comeBack() {
        isLeaving = false
        cutOff?.cancel()
        endBackgroundTime()
    }

    private func endBackgroundTime() {
        guard background != .invalid else { return }
        UIApplication.shared.endBackgroundTask(background)
        background = .invalid
    }
}
