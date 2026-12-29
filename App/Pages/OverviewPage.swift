import SwiftUI

/// The home page: one big switch, what it is doing, the setup, and a site check.
struct OverviewPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xxl) {
                Hero()
                StrategyBanner()
                UpdateLink()
                VStack(spacing: Space.md) {
                    StatsRow()
                    TrafficRow()
                }
                SetupCard()
                CheckCard()
                if !model.hostsSeen.isEmpty { RecentSitesCard() }
            }
            .frame(maxWidth: Space.column)
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.xxl)
            .frame(maxWidth: .infinity)
        }
        .background { AccentGlow(isOn: model.isOn) }
        .navigationTitle("Overview")
        .navigationBarTitleDisplayMode(.inline)
        .settingsButton()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(model.isOn ? String(localized: "Turn Off") : String(localized: "Turn On"),
                       systemImage: model.isOn ? "stop.fill" : "play.fill") { model.toggle() }
                    .accessibilityLabel(model.isOn ? String(localized: "Turn bypass off") : String(localized: "Turn bypass on"))
            }
        }
    }
}

// MARK: - Hero

private struct Hero: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.lg) {
            PowerButton(state: model.state) { model.toggle() }
                .padding(.vertical, Space.lg)
            VStack(spacing: Space.xs) {
                Text(headline)
                    .font(.title.weight(.semibold))
                Text(subline)
                    .font(.callout)
                    .foregroundStyle(failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .usualLineLimit(4)
                if let strategy = model.mobileStrategyInUse {
                    Label("On mobile data: \(strategy.name)", systemImage: "antenna.radiowaves.left.and.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity)
    }

    private var failed: Bool { if case .failed = model.state { true } else { false } }

    private var headline: String {
        switch model.state {
        case .stopped: String(localized: "Bypass is off")
        case .starting: String(localized: "Starting…")
        case .stopping: String(localized: "Stopping…")
        case .running: String(localized: "Bypass is on")
        case .failed: String(localized: "The bypass stopped")
        }
    }

    private var subline: String {
        switch model.state {
        case .stopped: String(localized: "Tap the button. Every app's traffic then goes through tpws on this device, as a local VPN.")
        case .starting, .stopping: String(localized: "Setting up the local VPN and tpws.")
        case .running: String(localized: "Every app goes through tpws with \((model.mobileStrategyInUse ?? model.activeStrategy).name). Nothing leaves this device through a server.")
        case .failed(let message): message
        }
    }
}

/// The round switch, the same as ZapretMac's.
struct PowerButton: View {
    let state: AppModel.State
    var size: CGFloat = 148
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale: CGFloat { size / 148 }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(Palette.accent.opacity(isOn ? 0.18 : 0))
                    .frame(width: size + 48 * scale, height: size + 48 * scale)
                    .blur(radius: 12 * scale)
                Circle()
                    .strokeBorder(isOn ? AnyShapeStyle(Palette.accent.opacity(0.35)) : AnyShapeStyle(.quaternary),
                                  lineWidth: 8 * scale)
                    .frame(width: size + 24 * scale, height: size + 24 * scale)
                Circle()
                    .fill(fill)
                    .frame(width: size, height: size)
                    .launchTarget()
                    .shadow(color: isOn ? Palette.accent.opacity(0.45) : .black.opacity(0.12),
                            radius: (isOn ? 20 : 8) * scale, y: (isOn ? 8 : 4) * scale)
                    .overlay(Circle().strokeBorder(.white.opacity(isOn ? 0.25 : 0.08), lineWidth: 1))
                if isBusy {
                    BusyRing(lineWidth: 8 * scale)
                        .frame(width: size + 24 * scale, height: size + 24 * scale)
                        .transition(.opacity)
                }
                Image(systemName: "power")
                    .font(.system(size: 52 * scale, weight: .semibold))
                    .foregroundStyle(isOn ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary))
                    .symbolEffect(.pulse, isActive: isBusy)
            }
            .contentShape(Circle())
            .pointerHighlight(Circle())
        }
        .buttonStyle(PressScale())
        .sensoryFeedback(.impact(weight: .medium), trigger: isOn)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: state)
        .accessibilityLabel("Bypass")
        .accessibilityValue(spokenState)
        .accessibilityHint(isOn ? String(localized: "Turns the bypass off") : String(localized: "Turns the bypass on"))
        .accessibilityAddTraits(.isToggle)
    }

    private var spokenState: String {
        switch state {
        case .running: String(localized: "On")
        case .starting: String(localized: "Starting…")
        case .stopping: String(localized: "Stopping…")
        case .stopped, .failed: String(localized: "Off")
        }
    }

    private var isOn: Bool { state == .running || state == .starting }
    private var isBusy: Bool { state == .starting || state == .stopping }

    private var fill: AnyShapeStyle {
        isOn ? AnyShapeStyle(Palette.heroFill) : AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground))
    }
}

/// A light that goes around the button's ring while the tunnel starts or stops.
private struct BusyRing: View {
    let lineWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.1) / 1.1
            Circle()
                .inset(by: lineWidth / 2)
                .trim(from: 0, to: 0.3)
                .stroke(Palette.accentText, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(turn * 360))
        }
    }
}

/// Shrinks a little while pressed, in place of the Mac's hover.
private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Stats

private struct StatsRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AdaptiveRow(spacing: Space.md) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                StatTile(title: "Running for", symbol: "clock",
                         value: model.startedAt.map { Uptime.format(context.date.timeIntervalSince($0)) } ?? "—")
            }
            StatTile(title: "Connections", symbol: "arrow.left.arrow.right",
                     value: model.isOn ? model.connections.formatted() : "—")
            StatTile(title: "Sites seen", symbol: "globe",
                     value: model.isOn ? model.hostsSeen.count.formatted() : "—")
        }
        // Tiles share the height of the one with the longest title.
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct StatTile: View {
    let title: LocalizedStringKey
    let symbol: String
    let value: String
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .caption) private var symbolHeight: CGFloat = 16

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            // Large text needs the room more than the symbol does.
            if !textSize.isAccessibilitySize {
                // The symbol has its own line, so a long title gets the tile's whole width.
                Image(systemName: symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    // Symbols differ in height; the titles beside each other stay on one line.
                    .frame(height: symbolHeight)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .usualLineLimit(2)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Space.md)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(value == "—" ? String(localized: "No data") : value)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - Setup

private struct SetupCard: View {
    @Environment(AppModel.self) private var model

    private var includeCount: Int { model.includeSites.filter(\.isEnabled).count }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            CardRow(title: "Strategy", symbol: "slider.horizontal.3",
                    caption: String(localized: "How tpws changes your traffic so the filter cannot read it.")) {
                Menu {
                    StrategyPicker(selection: $model.selection, custom: model.customStrategies)
                } label: {
                    HStack(spacing: Space.xs) {
                        Text(model.activeStrategy.name).usualLineLimit(1).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                    }
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.accentText)
                }
                .accessibilityLabel("Strategy")
                .accessibilityValue(model.activeStrategy.name)
            }
            Divider().padding(.leading, 52)
            CardRow(title: "Sites", symbol: "globe",
                    caption: model.scope == .listOnly && includeCount == 0
                        ? String(localized: "Your list is empty. Add sites on the Sites page, or choose All sites.")
                        : (model.scope == .allSites ? String(localized: "Every site goes through the bypass.")
                                                    : String(localized: "Only the \(includeCount) sites in your list."))) {
                Picker("Sites", selection: $model.scope) {
                    Text("All sites").tag(Scope.allSites)
                    Text("My list").tag(Scope.listOnly)
                }
                .segmentedOrMenu()
                .labelsHidden()
                .fixedSize()
            }
            Divider().padding(.leading, 52)
            CardRow(title: "Encrypted DNS", symbol: "lock.shield",
                    caption: String(localized: "Looks up site names over HTTPS, so DNS blocks do not apply.")) {
                Picker("Encrypted DNS", selection: $model.dns) {
                    Text("Cloudflare").tag(DNSChoice.cloudflare)
                    Text("Google").tag(DNSChoice.google)
                }
                .labelsHidden()
                .fixedSize()
            }
        }
        .card()
    }
}

private struct CardRow<Control: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    let caption: String
    @ViewBuilder var control: Control

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // On a phone the caption gets the full width under the title and control.
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Space.md) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Palette.accentText)
                    .symbolColumn()
                    .accessibilityHidden(true)
                Text(title).font(.body.weight(.medium))
                    // The title and what it means are read together, before the control.
                    .accessibilityLabel { _ in
                        Text(title)
                        Text(caption)
                    }
                if !textSize.isAccessibilitySize {
                    Spacer(minLength: Space.sm)
                    control
                }
            }
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, textSize.isAccessibilitySize ? 0 : 24 + Space.md)
                .accessibilityHidden(true)
            // Large text leaves no room beside the title.
            if textSize.isAccessibilitySize { control.padding(.top, Space.sm) }
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
    }
}

// MARK: - Check a site

private struct CheckCard: View {
    @Environment(AppModel.self) private var model
    @State private var address = "https://discord.com"
    @State private var result: SiteCheck.Result?
    @State private var checking = false
    @State private var showFinder = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Label("Check a site", systemImage: "checkmark.seal")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            AdaptiveRow {
                TextField("https://example.com", text: $address)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Address")
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(check)
                Button("Check", action: check)
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accent)
                    .disabled(checking || address.isEmpty)
            }
            if checking {
                ProgressView().frame(maxWidth: .infinity, alignment: .leading)
            } else if let result {
                Label(result.text, systemImage: result.symbol)
                    .font(.callout)
                    .foregroundStyle(result.color)
                    .accessibilityRemoveTraits(.isSelected)
                if result.verdict == .blocked {
                    Button("Find a Strategy", systemImage: "wand.and.sparkles") { showFinder = true }
                        .buttonStyle(.bordered)
                }
            }
            Text(model.isOn ? String(localized: "Opens the address through the bypass.")
                            : String(localized: "The bypass is off: this opens the address directly."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(Space.lg)
        .card()
        .sheet(isPresented: $showFinder) { FinderSheet(initialSites: address) }
        #if DEBUG
        .onAppear { if FinderSample.current != nil { showFinder = true } }
        #endif
    }

    private func check() {
        checking = true
        result = nil
        Task {
            let address = address
            let throughBypass = model.isOn
            let answer = await SiteCheck.run(address)
            result = answer
            RecentResults.remember(answer, address: address, throughBypass: throughBypass)
            if result?.verdict != .blocked { WatchStore.shared.siteOpened(address, model: model) }
            checking = false
            if let result { Announce.now(result.text) }
        }
    }
}

enum SiteCheck {
    enum Verdict {
        case opened
        /// The site was reached and answered with an HTTP error: no strategy changes that.
        case siteError
        case blocked
    }

    struct Result {
        let verdict: Verdict
        let text: String

        var symbol: String {
            switch verdict {
            case .opened: "checkmark.circle.fill"
            case .siteError: "exclamationmark.triangle.fill"
            case .blocked: "xmark.octagon.fill"
            }
        }

        var color: Color {
            switch verdict {
            case .opened: .green
            case .siteError: .orange
            case .blocked: .red
            }
        }
    }

    static func run(_ raw: String) async -> Result {
        var text = raw.trimmingCharacters(in: .whitespaces)
        if !text.contains("://") { text = "https://" + text }
        guard let url = URL(string: text) else { return Result(verdict: .blocked, text: String(localized: "That is not a web address.")) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 10)
        // GET, like a browser: some sites answer HEAD with an error. Only the start of the page is read.
        request.httpMethod = "GET"
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let start = Date.now
        do {
            let (_, response) = try await session.bytes(for: request)
            let ms = Int(Date.now.timeIntervalSince(start) * 1000)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let host = FinderProbe.foreignHost(asked: url, answered: response.url) {
                return Result(verdict: .siteError, text: FinderProbe.redirectedMessage(host) + ". "
                              + String(localized: "On some networks that is the provider's block page."))
            }
            if code >= 400 {
                return Result(verdict: .siteError,
                              text: String(localized: "The site was reached, but it answered with an error (HTTP \(code))."))
            }
            return Result(verdict: .opened, text: String(localized: "Opened in \(ms) ms (HTTP \(code))."))
        } catch let error as URLError {
            return Result(verdict: .blocked, text: FinderProbe.describe(error))
        } catch {
            return Result(verdict: .blocked, text: error.localizedDescription)
        }
    }
}

// MARK: - Recent sites

private struct RecentSitesCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Label("Recent sites", systemImage: "clock.arrow.circlepath")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(model.hostsSeen.prefix(8), id: \.self) { host in
                HStack {
                    Text(host).font(.callout)
                    Spacer()
                    if !model.includeSites.contains(where: { $0.domain == host }) {
                        Button { model.addSites(host, excluded: false) } label: {
                            Label("Add to My list", systemImage: "plus.circle")
                                .labelStyle(.iconOnly)
                                .touchArea(vertical: 6)
                        }
                        .accessibilityLabel("Add \(host) to My list")
                    }
                }
            }
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}
