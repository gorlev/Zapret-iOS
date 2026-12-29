import SwiftUI

/// The first start: what Zapret is, how it works, and turning it on, so iOS's
/// question about a VPN does not come as a surprise.
struct WelcomeView: View {
    /// Closes the introduction.
    let finish: () -> Void
    /// Opened again from Settings: it can be closed on every page.
    let isReplay: Bool
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var page: Step

    enum Step: Int, CaseIterable { case hello, how, start }

    init(page: Step = .hello, isReplay: Bool = false, finish: @escaping () -> Void) {
        _page = State(initialValue: page)
        self.isReplay = isReplay
        self.finish = finish
    }

    var body: some View {
        TabView(selection: $page) {
            WelcomePage(title: "Welcome to Zapret", text: "Opens the sites your provider blocks, with one switch.") {
                Circle()
                    .fill(Palette.heroFill)
                    .frame(width: 132, height: 132)
                    .launchTarget()
                    .overlay(ShieldMark(gap: 0.02, size: 88))
                    .shadow(color: Palette.accent.opacity(0.4), radius: 20, y: 8)
            } more: {
                VStack(alignment: .leading, spacing: Space.lg) {
                    WelcomePoint(symbol: UIDevice.current.symbol, title: "Runs on your device",
                                 text: "It is a local VPN. There is no server and no account.")
                    WelcomePoint(symbol: "square.grid.2x2", title: "Works in every app",
                                 text: "Browsers, Discord, YouTube, and the rest. You set up nothing in them.")
                    WelcomePoint(symbol: "lock.shield", title: "Keeps to itself",
                                 text: "Site names are looked up over encrypted DNS, and Zapret collects nothing.")
                }
            }
            .tag(Step.hello)
            WelcomePage(title: "How it gets through",
                        text: "Your provider's filter reads the site's name at the start of a connection and cuts it off. Zapret sends that start in pieces, so the filter finds no name. The site gets all of it, as always.") {
                PacketScene()
            }
            .tag(Step.how)
            startPage.tag(Step.start)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .safeAreaInset(edge: .bottom) { controls }
        .overlay(alignment: .topTrailing) {
            if isReplay {
                Button(role: .close, action: finish)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .padding(.horizontal, Space.lg)
                    .accessibilitySortPriority(1)
            }
        }
        .background { AccentGlow(isOn: true) }
        .sensoryFeedback(.success, trigger: model.state == .running) { $1 }
    }

    private var isOn: Bool { model.state == .running }

    private var startPage: some View {
        WelcomePage(title: isOn ? "Bypass is on" : "Turn it on", text: isOn
            ? "If a site still does not open, Find a Strategy tests which way works on your network."
            : "iOS asks to add a VPN configuration. Allow it: that is how Zapret reaches the traffic of every app.") {
            PowerButton(state: model.state) { model.toggle() }
        } more: {
            if case .failed(let message) = model.state {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Dots and buttons

    private var controls: some View {
        VStack(spacing: Space.md) {
            HStack(spacing: Space.sm) {
                ForEach(Step.allCases, id: \.self) { step in
                    Capsule()
                        .fill(step == page ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.tertiary))
                        .frame(width: step == page ? 20 : 8, height: 8)
                }
            }
            .animation(.snappy, value: page)
            .padding(.bottom, Space.sm)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Page \(page.rawValue + 1) of \(Step.allCases.count)")

            Button(action: primary) {
                Text(primaryTitle)
                    .font(.headline)
                    .foregroundStyle(Palette.onAccent)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .keyboardShortcut(.defaultAction)
            .tint(Palette.accent)
            .disabled(page == .start && (model.state == .starting || model.state == .stopping))

            // Keeps its height on the other pages, so the big button stays in place.
            Button(isOn ? "Find a Strategy" : "Not Now", action: secondary)
                .font(.callout)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.accentText)
                .frame(minHeight: 44)
                .opacity(hasSecondary ? 1 : 0)
                // With large text the page needs that room.
                .frame(height: textSize.isAccessibilitySize && !hasSecondary ? 0 : nil)
                .disabled(!hasSecondary)
                .accessibilityHidden(!hasSecondary)
        }
        // The buttons stay on screen while the text scrolls: they grow, but not over the page.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .controlSize(.extraLarge)
        .frame(maxWidth: 420)
        .padding(.horizontal, Space.xxl)
        .padding(.top, Space.md)
    }

    /// Find a Strategy cannot open from here while Settings is under the introduction.
    private var hasSecondary: Bool { page == .start && !(isReplay && isOn) }

    private var primaryTitle: LocalizedStringKey {
        if page != .start { "Continue" } else if isOn { "Done" } else { "Turn On" }
    }

    private func primary() {
        if let next = Step(rawValue: page.rawValue + 1) {
            withAnimation { page = next } completion: {
                // VoiceOver starts at the top of the new page, not on Continue again.
                AccessibilityNotification.ScreenChanged().post()
            }
        } else if isOn {
            finish()
        } else {
            Task { await model.start() }
        }
    }

    private func secondary() {
        finish()
        // Opens over the first page, with the usual sites filled in.
        if isOn { WatchStore.shared.finder = .init(sites: "") }
    }
}

/// One page: a picture, a title, a sentence, and room for more.
private struct WelcomePage<Art: View, More: View>: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    @ViewBuilder var art: Art
    @ViewBuilder var more: More
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.horizontalSizeClass) private var width

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xxl) {
                art.frame(height: 176)
                VStack(spacing: Space.md) {
                    Text(title)
                        .font(.title.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(text)
                        .font(.body)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                more
            }
            .frame(maxWidth: 420)
            // Long words in large text need the width.
            .padding(.horizontal, textSize.isAccessibilitySize ? Space.md : Space.xxl)
            .padding(.top, Space.sm)
            .padding(.bottom, Space.lg)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // In the middle of an iPad's screen; a phone's page starts at the top.
        .defaultScrollAnchor(width == .regular ? .center : .top, for: .alignment)
    }
}

extension WelcomePage where More == EmptyView {
    init(title: LocalizedStringKey, text: LocalizedStringKey, @ViewBuilder art: () -> Art) {
        self.init(title: title, text: text, art: art) { EmptyView() }
    }
}

private struct WelcomePoint: View {
    let symbol: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: Space.lg) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Palette.accentText)
                .symbolColumn(32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Whether the introduction still has to be shown.
enum Welcome {
    static let doneKey = "welcome.done"

    /// People who used the bypass before this version do not need it.
    static func prepare() {
        guard UserDefaults.standard.object(forKey: doneKey) == nil else { return }
        UserDefaults.standard.set(FileManager.default.fileExists(atPath: AppGroup.configURL.path), forKey: doneKey)
    }

    #if DEBUG
    /// ZAPRET_WELCOME=0, 1 or 2 opens that page, for screenshots.
    static let sample = ProcessInfo.processInfo.environment["ZAPRET_WELCOME"].flatMap(Int.init).flatMap(WelcomeView.Step.init)
    /// The other sample states show the app itself.
    static let isSkipped = ProcessInfo.processInfo.environment.keys.contains { $0.hasPrefix("ZAPRET_") } && sample == nil
    #endif
}
