import SwiftUI
import UserNotifications

/// The card under the big switch when watched sites stopped opening.
struct StrategyBanner: View {
    @Environment(AppModel.self) private var model
    private let store = WatchStore.shared

    var body: some View {
        if let outage = store.outage(model) {
            HStack(alignment: .firstTextBaseline, spacing: Space.md) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .symbolColumn()
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Space.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your strategy stopped working").font(.body.weight(.medium))
                        Text("Zapret could not open \(outage.sites.formatted(.list(type: .and))) through the bypass.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    // One under the other when large text leaves no room.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.sm) { buttons(outage) }
                        VStack(alignment: .leading, spacing: Space.sm) { buttons(outage) }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Space.lg)
            .card()
        }
    }

    @ViewBuilder private func buttons(_ outage: StrategyWatch.Outage) -> some View {
        Button("Find a Strategy", systemImage: "wand.and.sparkles") { store.openFinder(for: outage.sites) }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accent)
        Button("Dismiss") { withAnimation { store.dismiss() } }
            .buttonStyle(.bordered)
    }
}

/// Keeps the watch's sites and findings current while the app is open, and
/// opens Find a Strategy when its notification is tapped.
private struct StrategyWatchHost: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Bindable private var store = WatchStore.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $store.finder) { FinderSheet(initialSites: $0.sites) }
            .onChange(of: model.sites, initial: true) { store.refreshSites(model) }
            .onChange(of: model.scope) { store.refreshSites(model) }
            .task(id: phase) {
                // Subscriptions and the automatic list may have changed since.
                if phase == .active { store.refreshSites(model) }
                // The extension writes its findings to a file: look while the app is in front.
                while !Task.isCancelled, phase == .active {
                    store.refresh()
                    try? await Task.sleep(for: .seconds(10))
                }
            }
            .onChange(of: store.outage(model) == nil, initial: true) { _, isOver in
                // Dismissed, over, or another strategy: the notification is no longer true.
                if !isOver { Announce.now(String(localized: "Your strategy stopped working")) }
                if isOver { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [WatchNotice.id]) }
            }
    }
}

extension View {
    /// Put it on the root view, inside the model's environment.
    func strategyWatch() -> some View { modifier(StrategyWatchHost()) }
}
