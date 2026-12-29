import SwiftUI

/// Settings > Help: the way to a problem report.
struct HelpSection: View {
    @State private var showingReport = false

    var body: some View {
        Section {
            Button("Problem Report…", systemImage: "exclamationmark.bubble") { showingReport = true }
                .sheet(isPresented: $showingReport) { ProblemReportSheet() }
        } header: {
            Text("Help")
        } footer: {
            Text("If Zapret does not work for you, this makes a text you can send to the developer.")
        }
    }
}

/// Shows the exact text of a problem report, to copy or share. Nothing is sent by itself.
struct ProblemReportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text: String?
    @State private var copies = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.lg) {
                    Text("Zapret takes out site names, IP addresses, and Wi-Fi names. Read the text before you share it; nothing is sent by itself.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if let text {
                        Text(verbatim: text)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .padding(Space.lg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, Space.lg)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Problem Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Copy", systemImage: copies > 0 ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = text
                        copies += 1
                    }
                    .sensoryFeedback(.success, trigger: copies)
                    .disabled(text == nil)
                    ShareLink(item: text ?? "").disabled(text == nil)
                }
            }
        }
        .tint(Palette.tint)
        .task { text = await ProblemReport.current(model).makeText() }
    }
}
