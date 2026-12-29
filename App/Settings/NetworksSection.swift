import NetworkExtension
import SwiftUI

/// Settings > Networks: another strategy on mobile data, and Wi-Fi networks
/// where the bypass stays off.
struct NetworksSection: View {
    @Environment(AppModel.self) private var model
    @Bindable private var prefs = AppPrefs.shared
    @State private var newName = ""
    /// The Wi-Fi this device is on. iOS tells it to an app with a VPN configuration, without asking for the location.
    @State private var currentName: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var networks = model.networks
        Section {
            Picker("On mobile data", selection: $networks.mobileStrategy) {
                Text("Same as Wi-Fi").tag(StrategySelection?.none)
                Section("Built-in") {
                    ForEach(Preset.all) { preset in
                        Label(preset.name, systemImage: preset.symbol)
                            .tag(StrategySelection?.some(.preset(preset.id)))
                    }
                }
                if !model.customStrategies.isEmpty {
                    Section("Yours") {
                        ForEach(model.customStrategies) { strategy in
                            Label(strategy.name, systemImage: "person.crop.circle")
                                .tag(StrategySelection?.some(strategy.selection))
                        }
                    }
                }
            }
            .menuOrPage()
        } header: {
            Text("Networks")
        } footer: {
            Text("Your mobile provider may need another strategy than your Wi-Fi. Zapret switches by itself when Keep the bypass on is on. When it is off, Zapret switches the next time you open it.")
        }
        Section {
            ForEach(networks.wifiOff, id: \.self) { name in
                Text(verbatim: name)
                    .foregroundStyle(prefs.keepOn ? .primary : .secondary)
            }
            .onDelete { networks.wifiOff.remove(atOffsets: $0) }
            if let currentName, let names = WiFiNames.adding(currentName, to: networks.wifiOff) {
                Button { networks.wifiOff = names } label: {
                    Label {
                        Text("Add “\(currentName)”")
                            .foregroundStyle(prefs.keepOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        Text("The Wi-Fi you are on now")
                    } icon: {
                        Image(systemName: "wifi")
                            .foregroundStyle(prefs.keepOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    }
                }
                .disabled(!prefs.keepOn)
            }
            AdaptiveRow {
                TextField("Wi-Fi name", text: $newName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(add)
                Button("Add", action: add)
                    .buttonStyle(.borderless)
                    .disabled(WiFiNames.adding(newName, to: networks.wifiOff) == nil)
            }
            .disabled(!prefs.keepOn)
        } header: {
            Text("Wi-Fi without the bypass")
        } footer: {
            if prefs.keepOn {
                VStack(alignment: .leading, spacing: Space.sm) {
                    Text("iOS turns the bypass off on these networks and back on when you leave them. Enter each name exactly as Wi-Fi settings show it. If you turn the bypass on while you are on one of them, iOS turns it off again, so remove the name first. To stop it from coming back on other networks, turn off Keep the bypass on.")
                    Text("If you do not remember a name, Settings → Wi-Fi → Edit lists the networks this device knows.")
                }
            } else {
                Text("Turn on Keep the bypass on to use this list. iOS then turns the bypass off on these networks and back on when you leave them.")
            }
        }
        .task(id: scenePhase) { if scenePhase == .active { currentName = await Self.currentWiFi() } }
    }

    private static func currentWiFi() async -> String? {
        #if DEBUG
        // The simulator has no Wi-Fi of its own.
        if let sample = ProcessInfo.processInfo.environment["ZAPRET_WIFI_SAMPLE"] { return sample }
        #endif
        return await NEHotspotNetwork.fetchCurrent()?.ssid
    }

    private func add() {
        guard let names = WiFiNames.adding(newName, to: model.networks.wifiOff) else { return }
        model.networks.wifiOff = names
        newName = ""
    }
}
