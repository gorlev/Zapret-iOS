import SwiftUI

/// Settings: whether UDP (calls and games) goes to the network while the bypass is on.
struct CallsSection: View {
    @Environment(AppModel.self) private var model
    @Bindable private var prefs = AppPrefs.shared

    var body: some View {
        Section {
            Toggle("Calls and games (UDP)", isOn: $prefs.allowUDP)
                .onChange(of: prefs.allowUDP) { model.restartIfRunning() }
        } footer: {
            Text("Voice and video calls and online games use UDP. While this is on, that traffic goes directly to the network, without the bypass. A network that blocks calls itself still blocks them. QUIC, the UDP that browsers use, stays off so they load sites through the bypass.")
        }
    }
}
