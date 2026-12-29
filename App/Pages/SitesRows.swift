import SwiftUI

/// A site or IP range in My list or Never Touch, with its on/off box.
struct SiteRow: View {
    let entry: SiteEntry
    let editing: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: Space.md) {
            if !editing {
                CheckBox(isOn: entry.isEnabled, action: toggle).accessibilityHidden(true)
            }
            Image(systemName: entry.isExcluded ? "hand.raised" : entry.isAddress ? "number" : "globe")
                .foregroundStyle(entry.isEnabled ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.tertiary))
                .symbolColumn()
                .hiddenInLargeText()
                .accessibilityHidden(true)
            Text(entry.domain)
                .foregroundStyle(entry.isEnabled ? .primary : .secondary)
        }
        .switchRow(isOn: entry.isEnabled, isActive: !editing, toggle: toggle)
    }
}

/// A subscribed list: its name, how many entries it has, and when it was
/// last downloaded, or why the last download failed.
struct SubscriptionRow: View {
    @Environment(AppModel.self) private var model
    let subscription: ListSubscription

    private var isUpdating: Bool { model.lists.updating.contains(subscription.uuid) }

    var body: some View {
        HStack(spacing: Space.md) {
            CheckBox(isOn: subscription.isEnabled) {
                model.setSubscriptionEnabled(subscription, !subscription.isEnabled)
            }
            .accessibilityHidden(true)
            Image(systemName: subscription.kind == .addresses ? "number" : "link")
                .foregroundStyle(subscription.isEnabled ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.tertiary))
                .symbolColumn()
                .hiddenInLargeText()
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(subscription.displayName)
                    .foregroundStyle(subscription.isEnabled ? .primary : .secondary)
                    .usualLineLimit(1)
                // On a phone the count shares the line under the name with the status.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    details
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .usualLineLimit(3)
            }
            Spacer(minLength: Space.xs)
            if isUpdating {
                ProgressView()
            } else {
                Button { Task { await model.lists.update(subscription.uuid) } } label: {
                    Label("Update Now", systemImage: "arrow.clockwise").labelStyle(.iconOnly).touchArea()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.accentText)
                // Also one of the row's swipe actions, which VoiceOver offers.
                .accessibilityHidden(true)
            }
        }
        .switchRow(isOn: subscription.isEnabled) {
            model.setSubscriptionEnabled(subscription, !subscription.isEnabled)
        }
    }

    private var countText: Text {
        subscription.kind == .addresses
            ? Text("\(subscription.count) IP addresses") : Text("\(subscription.count) sites")
    }

    /// "79,125 sites · Updated 2 minutes ago", or the count and why the last download failed.
    private var details: Text {
        if isUpdating { return Text("\(countText) · Downloading…") }
        if let error = subscription.lastError {
            let warning = Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(error)").foregroundStyle(.orange)
            return Text("\(countText)\n\(warning)")
        }
        if let date = subscription.lastUpdated {
            return Text("\(countText) · Updated \(date, format: .relative(presentation: .named, unitsStyle: .wide))")
        }
        return countText
    }
}

/// A site tpws added to the automatic list, with a button to keep it in
/// My list and a menu with the other actions.
struct AutoSiteRow: View {
    @Environment(AppModel.self) private var model
    let site: String

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: "wand.and.sparkles")
                .foregroundStyle(Palette.accentText)
                .symbolColumn()
                .hiddenInLargeText()
                .accessibilityHidden(true)
            Text(site)
            Spacer()
            Button { model.moveAutoSites([site], excluded: false) } label: {
                Label("Move to My List", systemImage: "plus.circle").labelStyle(.iconOnly).touchArea(horizontal: 6)
            }
                .accessibilityLabel("Move \(site) to My List")
                .buttonStyle(.borderless)
                .foregroundStyle(Palette.accentText)
            Menu {
                Button("Move to My List", systemImage: "plus.circle") { model.moveAutoSites([site], excluded: false) }
                Button("Move to Never Touch", systemImage: "hand.raised") { model.moveAutoSites([site], excluded: true) }
                Divider()
                Button("Delete", systemImage: "trash", role: .destructive) { model.deleteAutoSites([site]) }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Palette.accentText)
                    .touchArea(horizontal: 6)
            }
            .accessibilityValue(site)
            .buttonStyle(.borderless)
        }
    }
}

private extension View {
    /// The whole row is one switch for VoiceOver: the texts, on or off, and a double tap to change it.
    @ViewBuilder func switchRow(isOn: Bool, isActive: Bool = true, toggle: @escaping () -> Void) -> some View {
        let row = accessibilityElement(children: .combine)
            .accessibilityValue(isOn ? String(localized: "On") : String(localized: "Off"))
        if isActive {
            row.accessibilityAddTraits(.isToggle).accessibilityAction { toggle() }
        } else {
            row
        }
    }
}

/// The Mac's checkbox, as a tappable square.
private struct CheckBox: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isOn ? "checkmark.square.fill" : "square")
                .font(.title3)
                .foregroundStyle(isOn ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
                .touchArea(horizontal: 6)
        }
        .buttonStyle(.borderless)
    }
}
