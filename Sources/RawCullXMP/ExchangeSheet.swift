import RawCullXMPCore
import SwiftUI
import XMPSidecarKit
import XMPSidecarUI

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
                ProgressView("Reading sidecars…")
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                if results == nil {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                    Button(applyTitle) { Task { await apply() } }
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
        do {
            plan = direction == .export
                ? try await model.engine.planExport(folder: folder, items: model.items())
                : try await model.engine.planImport(folder: folder, items: model.items())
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
            case .createSidecar, .updateSidecar, .importRating: true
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
            case .importRating: "import"
            case .unchanged: "unchanged"
            case .conflict: "conflict"
            case .skipped: "skipped"
            case .failed: "failed"
            }
            counts[key, default: 0] += 1
        }
        let order = ["create", "update", "import", "conflict", "skipped", "failed", "unchanged"]
        return order.compactMap { key in counts[key].map { "\($0) \(key)" } }.joined(separator: " · ")
    }

    // MARK: - Apply

    private func apply() async {
        guard let plan else { return }
        working = true
        defer { working = false }
        let applied: [XMPApplyResult]
        do {
            let outcome = try await model.engine.apply(plan, resolutions: resolutions)
            applied = outcome.results
            if let stateError = outcome.stateError {
                // Sidecars were written but the exchange state was not saved.
                // The results still hold values to import; the next plan finds
                // the written files in step.
                failure = stateError.localizedDescription
            }
        } catch {
            failure = error.localizedDescription
            return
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
        List(results.filter { $0.outcome != .unchanged && $0.outcome != .skipped }) { result in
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
            if results.allSatisfy({ $0.outcome == .unchanged || $0.outcome == .skipped }) {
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
