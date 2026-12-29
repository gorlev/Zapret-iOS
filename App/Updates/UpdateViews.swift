import SwiftUI

extension View {
    /// Looks for a new version when the app comes to the front, at most once a day.
    func checksForUpdates() -> some View { modifier(ChecksForUpdates()) }
}

private struct ChecksForUpdates: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.onChange(of: scenePhase, initial: true) {
            if scenePhase == .active { Task { await UpdateChecker.shared.checkIfDue() } }
        }
    }
}

/// The quiet line on Overview that says a newer version exists. Shows nothing otherwise.
struct UpdateLink: View {
    private let updates = UpdateChecker.shared

    var body: some View {
        if let release = updates.available, UpdateCheck.isAllowed(release.url) {
            Link(destination: release.url) {
                Label("Version \(release.version) is available", systemImage: "arrow.down.circle")
                    .font(.callout)
            }
            .tint(Palette.accentText)
            .accessibilityHint("Opens the release page in your browser")
        }
    }
}

/// The Settings section: the automatic check and Check Now with its answer.
struct UpdatesSection: View {
    @AppStorage(UpdateChecker.automaticKey) private var automatic = true
    private let updates = UpdateChecker.shared

    var body: some View {
        Section {
            Toggle("Check for new versions", isOn: $automatic)
            HStack {
                Button("Check Now") { Task { await updates.checkNow() } }
                    .disabled(updates.isChecking)
                Spacer()
                if updates.isChecking { ProgressView() }
            }
            if let answer = updates.answer { answerRow(answer) }
        } header: {
            // Check Now adds its answer below the button: VoiceOver says it.
            Text("Updates").onChange(of: updates.answer) { _, answer in
                if let answer { Announce.now(Self.words(for: answer)) }
            }
        } footer: {
            Text("Asks GitHub for the latest release, at most once a day. Nothing is downloaded or installed for you.")
        }
    }

    @ViewBuilder private func answerRow(_ answer: UpdateOutcome) -> some View {
        switch answer {
        case .available(let release):
            if UpdateCheck.isAllowed(release.url) {
                Link("Version \(release.version) is available", destination: release.url)
            }
        case .upToDate:
            Text("Zapret is up to date.").foregroundStyle(.secondary)
        case .failed(let failure):
            Text(Self.message(for: failure)).foregroundStyle(.secondary)
        }
    }

    private static func words(for answer: UpdateOutcome) -> String {
        switch answer {
        case .available(let release): String(localized: "Version \(release.version) is available")
        case .upToDate: String(localized: "Zapret is up to date.")
        case .failed(let failure): message(for: failure)
        }
    }

    private static func message(for failure: UpdateFailure) -> String {
        switch failure {
        case .offline: String(localized: "GitHub could not be reached. Check your internet connection and try again.")
        case .noRelease: String(localized: "No release has been published yet.")
        case .rateLimited: String(localized: "GitHub is limiting requests from your network. Try again later.")
        case .server(let code): String(localized: "The server answered with error \(code).")
        case .unreadable: String(localized: "The answer from GitHub could not be read.")
        }
    }
}
