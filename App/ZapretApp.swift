import SwiftUI

@main
struct ZapretApp: App {
    @State private var model = AppModel()

    init() {
        WatchStore.shared.receiveTaps()
        Welcome.prepare()
    }

    var body: some Scene {
        WindowGroup {
            FirstView()
                .launchCurtain()
                .environment(model)
                .tint(Palette.tint)
                .checksForUpdates()
                .announcesBypass(model)
                .task {
                    WidgetSync.update(model)
                    if AppPrefs.shared.startOnLaunch { await model.startOnLaunch() }
                }
                .onChange(of: model.state) { WidgetSync.update(model) }
                .onChange(of: model.presetID) { WidgetSync.update(model) }
        }
    }
}

/// The introduction on the first start, then the app.
private struct FirstView: View {
    @AppStorage(Welcome.doneKey) private var isWelcomed = false

    var body: some View {
        #if DEBUG
        if let page = Welcome.sample { WelcomeView(page: page) {} } else if Welcome.isSkipped { RootView() } else { content }
        #else
        content
        #endif
    }

    @ViewBuilder private var content: some View {
        if isWelcomed {
            RootView().transition(.opacity)
        } else {
            WelcomeView { withAnimation { isWelcomed = true } }.transition(.opacity)
        }
    }
}

/// The four pages of ZapretMac's sidebar, as tabs on iPhone and a sidebar on iPad.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: Page = .overview

    enum Page: Hashable { case overview, strategies, sites, log }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Overview", systemImage: "shield.lefthalf.filled", value: .overview) {
                NavigationStack { OverviewPage() }
            }
            Tab("Strategies", systemImage: "slider.horizontal.3", value: .strategies) {
                NavigationStack { StrategiesPage() }
            }
            Tab("Sites", systemImage: "globe", value: .sites) {
                NavigationStack { SitesPage() }
            }
            .badge(model.scope == .listOnly ? model.includeSites.filter(\.isEnabled).count : 0)
            Tab("Log", systemImage: "text.alignleft", value: .log) {
                NavigationStack { LogPage() }
            }
        }
        .tabViewStyle(.sidebarAdaptable)
        .strategyWatch()
    }
}
