import AppKit
import RawCullXMPCore
import SwiftUI

/// RawCull's Copy sheet with the new "XMP Sidecars" section from the design.
struct CopySheet: View {
    @Environment(CatalogModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var taggedOnly = true
    @State private var minimumRating = 2
    @State private var dryRun = true
    @State private var copySidecars = true
    @State private var writeSidecarsFirst = true
    @State private var destination: URL?
    @State private var working = false
    @State private var outcome: CopyOutcome?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Copy Options").font(.headline).foregroundStyle(.secondary)
            Picker("Copy", selection: $taggedOnly) {
                Text("Tagged files").tag(true)
                Text("By minimum rating").tag(false)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            if !taggedOnly {
                Stepper("Minimum rating: \(minimumRating)", value: $minimumRating, in: 0 ... 5)
            }
            HStack {
                Toggle("Dry run", isOn: $dryRun)
                if dryRun {
                    Label("No files will be copied", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Copy XMP sidecars with the RAW files", isOn: $copySidecars)
                    Toggle("Write changed ratings to sidecars before copying", isOn: $writeSidecarsFirst)
                    Text("Ignored in a dry run. If a sidecar conflicts or is newer, Copy stops and opens Export.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text("XMP Sidecars").bold()
            }

            Divider()
            LabeledContent("Source", value: model.folder?.path(percentEncoded: false) ?? "")
            LabeledContent("Destination") {
                HStack {
                    Text(destination?.path(percentEncoded: false) ?? "Not selected")
                        .lineLimit(1).truncationMode(.middle)
                    Button("Select destination") { chooseDestination() }
                }
            }

            if working {
                ProgressView("Copying files…")
            }
            if let failure {
                Text(failure).foregroundStyle(.red)
            }
            if let outcome {
                outcomeView(outcome)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Copy") { Task { await copy() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(destination == nil || working)
            }
        }
        .padding()
        .frame(width: 640, height: 640)
    }

    private func chooseDestination() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Select"
        if panel.runModal() == .OK {
            destination = panel.url
        }
    }

    private func copy() async {
        guard let source = model.folder, let destination else { return }
        working = true
        failure = nil
        outcome = nil
        defer { working = false }
        let request = CopyRequest(
            source: source,
            destination: destination,
            selection: taggedOnly ? .tagged : .minimumRating(minimumRating),
            dryRun: dryRun,
            copySidecars: copySidecars,
            writeSidecarsFirst: writeSidecarsFirst,
        )
        do {
            outcome = try await CopyTask.run(
                request,
                files: model.photos.map(\.name),
                ratings: model.ratings,
                engine: model.engine,
            )
            model.refresh()
        } catch {
            failure = error.localizedDescription
        }
    }

    @ViewBuilder
    private func outcomeView(_ outcome: CopyOutcome) -> some View {
        switch outcome {
        case .nothingToCopy:
            Text("Nothing to copy: no photos match the selection.")
        case let .needsExport(conflicts):
            VStack(alignment: .leading) {
                Text("Copy stopped: \(conflicts.count) sidecars need a decision first (\(conflicts.joined(separator: ", "))).")
                    .foregroundStyle(.orange)
                Button("Open Export Ratings to XMP…") { model.activeSheet = .export }
            }
        case let .finished(report):
            VStack(alignment: .leading, spacing: 4) {
                let sidecars = report.fileList.count { $0.lowercased().hasSuffix(".xmp") }
                Text("rsync exit \(report.exitCode) · \(report.fileList.count - sidecars) RAW files · \(sidecars) sidecars"
                    + (report.sidecarsWritten.isEmpty ? "" : " · \(report.sidecarsWritten.count) sidecars written first"))
                    .foregroundStyle(report.exitCode == 0 ? Color.primary : .red)
                ScrollView {
                    Text(report.output.joined(separator: "\n"))
                        .font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 140)
                .background(.quaternary.opacity(0.3))
            }
        }
    }
}
