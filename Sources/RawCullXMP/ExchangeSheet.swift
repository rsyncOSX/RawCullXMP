import RawCullXMPCore
import SwiftUI
import XMPSidecarKit
import XMPSidecarUI

/// The latest progress report, kept on the main actor for the sheet.
@MainActor @Observable
final class ExchangeProgressModel {
    private(set) var current: XMPExchangeProgress?

    /// A handler for the engine: hops to the main actor and keeps the
    /// furthest report, as hops may arrive out of order.
    nonisolated func handler() -> XMPProgressHandler {
        { progress in
            Task { @MainActor in self.update(progress) }
        }
    }

    func reset() {
        current = nil
    }

    private func update(_ progress: XMPExchangeProgress) {
        if let current, current.phase == progress.phase, current.completed >= progress.completed {
            return
        }
        current = progress
    }
}

/// The export and import previews from the design, built on
/// `XMPSidecarUI.XMPExchangePlanList`.
struct ExchangeSheet: View {
    @Environment(CatalogModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let direction: XMPExchangeDirection

    @State private var plan: XMPExchangePlan?
    @State private var resolutions: [String: ConflictResolution] = [:]
    @State private var showUnchanged = false
    @State private var results: [XMPApplyResult]?
    @State private var working = false
    @State private var failure: String?
    @State private var progress = ExchangeProgressModel()
    @State private var applyTask: Task<Void, Never>?

    private var title: String {
        direction == .export ? "Export Ratings to XMP Sidecars" : "Import Ratings from XMP Sidecars"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3).bold()
            if let folder = model.folder {
                Text(folder.path(percentEncoded: false)).font(.caption).foregroundStyle(.secondary)
            }
            if let results {
                resultList(results)
                if let failure {
                    Text(failure).foregroundStyle(.red)
                }
            } else if let plan {
                Toggle("Show unchanged (\(plan.entries.count { $0.action == .unchanged }))", isOn: $showUnchanged)
                XMPExchangePlanList(plan: shown(plan), resolutions: $resolutions)
                Text(summary(plan)).font(.callout)
                if let failure {
                    Text(failure).foregroundStyle(.red)
                }
            } else if let failure {
                Text(failure).foregroundStyle(.red)
            } else {
                progressView(label: "Reading sidecars…")
            }
            if working {
                progressView(label: direction == .export ? "Writing sidecars…" : "Reading ratings…")
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                if working {
                    // Stops between files; the files already done are kept.
                    Button("Stop") { applyTask?.cancel() }
                        .keyboardShortcut(.cancelAction)
                } else if results == nil {
                    // Dismissing cancels the planning task too.
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
                if results == nil {
                    Button(applyTitle) { startApply() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(plan == nil || working || applyCount == 0)
                } else {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding()
        .frame(minWidth: 900, minHeight: 520)
        .task { await makePlan() }
    }

    // MARK: - Plan

    private func makePlan() async {
        guard let folder = model.folder else { return }
        progress.reset()
        let handler = progress.handler()
        do {
            plan = direction == .export
                ? try await model.engine.planExport(folder: folder, items: model.items(), progress: handler)
                : try await model.engine.planImport(folder: folder, items: model.items(), progress: handler)
        } catch is CancellationError {
            // The sheet was closed while planning; nothing was written.
        } catch {
            failure = error.localizedDescription
        }
    }

    private func shown(_ plan: XMPExchangePlan) -> XMPExchangePlan {
        guard !showUnchanged else { return plan }
        return XMPExchangePlan(
            folder: plan.folder,
            direction: plan.direction,
            naming: plan.naming,
            entries: plan.entries.filter { $0.action != .unchanged },
        )
    }

    private var applyCount: Int {
        guard let plan else { return 0 }
        return plan.entries.count { entry in
            switch entry.action {
            case .createSidecar, .updateSidecar, .clearSidecarRating, .importRating: true
            case .conflict: (resolutions[entry.fileName] ?? .skip) != .skip
            default: false
            }
        }
    }

    private var applyTitle: String {
        direction == .export ? "Export \(applyCount) Files" : "Import \(applyCount) Ratings"
    }

    private func summary(_ plan: XMPExchangePlan) -> String {
        var counts: [String: Int] = [:]
        for entry in plan.entries {
            let key = switch entry.action {
            case .createSidecar: "create"
            case .updateSidecar: "update"
            case .clearSidecarRating: "clear"
            case .importRating: "import"
            case .unchanged: "unchanged"
            case .conflict: "conflict"
            case .skipped: "skipped"
            case .failed: "failed"
            }
            counts[key, default: 0] += 1
        }
        let order = ["create", "update", "clear", "import", "conflict", "skipped", "failed", "unchanged"]
        return order.compactMap { key in counts[key].map { "\($0) \(key)" } }.joined(separator: " · ")
    }

    // MARK: - Progress

    private func progressView(label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let current = progress.current {
                ProgressView(value: current.fractionCompleted) {
                    Text(label)
                } currentValueLabel: {
                    Text("\(current.completed) of \(current.total) · \(current.fileName)")
                }
            } else {
                ProgressView(label)
            }
        }
    }

    // MARK: - Apply

    private func startApply() {
        applyTask = Task { await apply() }
    }

    private func apply() async {
        guard let plan else { return }
        working = true
        progress.reset()
        defer {
            working = false
            applyTask = nil
        }
        let outcome = await model.engine.apply(plan, resolutions: resolutions, progress: progress.handler())
        let applied = outcome.results
        if outcome.wasCancelled {
            let done = applied.count { $0.outcome != .cancelled }
            failure = "Stopped after \(done) of \(applied.count) files. Plan again to carry on."
        }
        if let stateError = outcome.stateError {
            // Sidecars were written but the exchange state was not saved. The
            // results still hold values to import; the next plan finds the
            // written files in step.
            failure = [failure, stateError.localizedDescription].compactMap(\.self).joined(separator: " ")
        }
        results = applied
        do {
            // Imported values (and "keep sidecar" choices on export) are stored
            // in the rating store first, then recorded.
            try await XMPExchangeAdapter.storeImported(applied, plan: plan, store: model.store, engine: model.engine)
        } catch {
            failure = error.localizedDescription
        }
        model.refresh()
        await model.checkSidecars()
    }

    private func resultList(_ results: [XMPApplyResult]) -> some View {
        List(results.filter { ![.unchanged, .skipped, .cancelled].contains($0.outcome) }) { result in
            HStack {
                Text(result.fileName)
                Spacer()
                switch result.outcome {
                case .written: Text("Sidecar written").foregroundStyle(.green)
                case let .importValue(rating):
                    let display = RatingDisplay(rating: XMPExchangeAdapter.rawCullRating(fromXMP: rating))
                    Text("Imported: \(display.label.nonEmpty ?? "unrated")")
                        .foregroundStyle(.blue)
                case let .failed(error): Text(error.localizedDescription).foregroundStyle(.red)
                default: EmptyView()
                }
            }
        }
        .overlay {
            if results.allSatisfy({ [.unchanged, .skipped, .cancelled].contains($0.outcome) }) {
                Text("Nothing changed.").foregroundStyle(.secondary)
            }
        }
    }
}

extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}
