import SwiftUI
import UniformTypeIdentifiers

/// Settings > Backup: everything the app holds as one file, out and back in.
struct BackupSection: View {
    @Environment(AppModel.self) private var model
    @State private var exporting = false
    @State private var document: BackupDocument?
    @State private var leftOut = 0
    @State private var importing = false
    /// The file that was read, waiting for Add or Replace.
    @State private var incoming: Backup?
    @State private var replacement: Backup?
    @State private var message: Message?

    private struct Message {
        let title: String
        let text: String
    }

    var body: some View {
        Section {
            Button("Export…", systemImage: "square.and.arrow.up", action: export)
                .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                              defaultFilename: fileName, onCompletion: exported)
                .alert("Replace everything?", isPresented: presented($replacement), presenting: replacement) { backup in
                    Button("Replace Everything", role: .destructive) { model.apply(backup, mode: .replace) }
                    Button("Cancel", role: .cancel) {}
                } message: { _ in
                    Text("Your settings, strategies, sites, and subscriptions are replaced by the ones in the file. This cannot be undone.")
                }
            Button("Import…", systemImage: "square.and.arrow.down") { importing = true }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: read)
                .alert("Import this backup?", isPresented: presented($incoming), presenting: incoming) { backup in
                    Button("Add to What I Have") { model.apply(backup, mode: .add) }
                    Button("Replace Everything", role: .destructive) { replacement = backup }
                    Button("Cancel", role: .cancel) {}
                } message: { backup in
                    Text(summary(backup))
                }
        } header: {
            Text("Backup")
        } footer: {
            Text("One file with your settings, strategies, sites, and subscriptions. It also opens in ZapretMac.")
                .alert(message?.title ?? "", isPresented: presented($message), presenting: message) { _ in
                    Button("OK", role: .cancel) {}
                } message: { message in
                    Text(message.text)
                }
        }
    }

    private var fileName: String {
        let date = Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))
        return String(localized: "Zapret Backup \(date)")
    }

    private func presented<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func export() {
        do {
            let file = try model.makeBackup().data()
            document = BackupDocument(data: file.data)
            leftOut = file.leftOut
            exporting = true
        } catch {
            message = Message(title: String(localized: "Could not save the backup"), text: error.localizedDescription)
        }
    }

    private func exported(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            message = Message(title: String(localized: "Could not save the backup"), text: error.localizedDescription)
        case .success where leftOut > 0:
            message = Message(title: String(localized: "Backup saved without \(leftOut) items"),
                              text: String(localized: "A backup holds only https subscriptions and strategies that change traffic. The others stay on this device."))
        case .success:
            break
        }
    }

    private func read(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            // Stop at the size limit instead of reading a huge file whole.
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: Backup.maxBytes + 1) ?? Data()
            incoming = try Backup.read(data, accents: Set(Theme.all.map(\.id)))
        } catch {
            message = Message(title: String(localized: "Could not import the backup"), text: Self.reason(error))
        }
    }

    private func summary(_ backup: Backup) -> String {
        let contents = [
            String(localized: "\(backup.strategies.count) strategies"),
            String(localized: "\(backup.sites.count) sites"),
            String(localized: "\(backup.subscriptions.count) subscriptions"),
        ].formatted(.list(type: .and))
        var lines = [String(localized: "The file has \(contents).")]
        if backup.skipped > 0 {
            lines.append(String(localized: "\(backup.skipped) entries are not accepted and will be left out."))
        }
        lines.append(String(localized: "Adding keeps your settings. Sharing and starting the bypass are never changed."))
        return lines.joined(separator: "\n\n")
    }

    private static func reason(_ error: Error) -> String {
        switch error as? Backup.Failure {
        case .notBackup: String(localized: "This file is not a Zapret backup. Nothing changed.")
        case .newerVersion: String(localized: "This backup comes from a newer version of Zapret. Update Zapret first. Nothing changed.")
        case .tooLarge: String(localized: "This file is too large to be a backup. Nothing changed.")
        case .damaged: String(localized: "This backup is damaged or incomplete. Nothing changed.")
        case .tooMany: String(localized: "This backup has more entries than Zapret takes. Nothing changed.")
        case nil: error.localizedDescription
        }
    }
}

private nonisolated struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
