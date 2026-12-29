import SwiftUI
import UIKit

/// Settings > Strategy: the watch, its sites, and what it did last.
struct StrategyWatchSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var sites = ""
    @FocusState private var isTyping: Bool
    private let store = WatchStore.shared

    var body: some View {
        Section {
            Toggle("Tell me when my strategy stops working",
                   isOn: Binding { store.settings.isEnabled } set: { store.setEnabled($0) })
            if store.settings.isEnabled {
                if store.isDenied { permissionRow }
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text("Sites to watch").accessibilityHidden(true)
                    TextField("Sites to watch", text: $sites, prompt: Text("The sites you check"))
                        .accessibilityLabel("Sites to watch")
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isTyping)
                        .onChange(of: isTyping) { if !isTyping { apply() } }
                        .onDisappear(perform: apply)
                    Text("One or two, separated by a space. Leave it empty to watch the sites you check on Overview, or the first ones in My list.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Last checked") {
                    if let date = store.record.lastCheck {
                        Text(date, format: .relative(presentation: .named))
                    } else {
                        Text("Not yet")
                    }
                }
            }
        } header: {
            Text("Strategy")
        } footer: {
            VStack(alignment: .leading, spacing: Space.sm) {
                if store.settings.isEnabled { Text(watching) }
                Text("While the bypass is on, Zapret opens at most two sites in the background, about every 30 minutes and after a network change. It looks up their names with your encrypted DNS and reads only the start of the answer. If a site fails, it also opens iana.org to see whether there is internet.")
            }
        }
        .onAppear { sites = store.settings.typed.joined(separator: " ") }
        .task(id: phase) { if phase == .active { await store.refreshPermission() } }
    }

    private var permissionRow: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Label("Notifications are off for Zapret. You will only see this on Overview.", systemImage: "bell.slash")
                .foregroundStyle(.secondary)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.borderless)
        }
    }

    private var watching: String {
        let watched = store.settings.sites
        if !watched.isEmpty {
            return String(localized: "Watching \(watched.formatted(.list(type: .and))). A site counts once it has opened through the bypass.")
        }
        return store.settings.typed.isEmpty
            ? String(localized: "No site to watch yet.")
            : String(localized: "The bypass does not change these sites. Add them to My list, or choose All sites on Overview.")
    }

    private func apply() { sites = store.setTyped(sites, model: model) }
}
