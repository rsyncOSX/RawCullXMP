import RawCullXMPCore
import SwiftUI

struct ContentView: View {
    @Environment(CatalogModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if let banner = model.banner {
                ImportBannerView(banner: banner)
            }
            if model.folder == nil {
                emptyState
            } else {
                HSplitView {
                    ThumbnailGridView()
                        .frame(minWidth: 320, idealWidth: 420)
                    LoupeView()
                        .frame(minWidth: 480)
                }
            }
            StatusBar()
        }
        .toolbar { toolbar }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(phases: .down) { press in handle(press) }
        .sheet(item: $model.activeSheet, onDismiss: { focused = true }, content: sheet)
        .alert(
            "RawCullXMP",
            isPresented: Binding(get: { model.errorMessage != nil }, set: {
                if !$0 {
                    model.errorMessage = nil
                }
            }),
            actions: { Button("OK") {} },
            message: { Text(model.errorMessage ?? "") },
        )
    }

    @ViewBuilder
    private func sheet(_ sheet: ActiveSheet) -> some View {
        switch sheet {
        case .export: ExchangeSheet(direction: .export)
        case .import: ExchangeSheet(direction: .import)
        case .copy: CopySheet()
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No catalog", systemImage: "folder")
        } description: {
            Text("Open a folder with RAW files. Use a copy of a shoot: XMP sidecars are written into it.")
        } actions: {
            Button("Open Catalog…") { model.chooseFolder() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        @Bindable var model = model
        ToolbarItemGroup {
            Picker("Filter", selection: $model.filter) {
                Text("All").tag(RatingFilter.all)
                Text("Rejected").tag(RatingFilter.rejected)
                Text("Keepers").tag(RatingFilter.keepers)
                ForEach(2 ... 5, id: \.self) { count in
                    Text(String(repeating: "★", count: count)).tag(RatingFilter.stars(count))
                }
            }
            .disabled(model.folder == nil)
            Button("Export", systemImage: "square.and.arrow.up") { model.activeSheet = .export }
                .disabled(model.folder == nil)
            Button("Import", systemImage: "square.and.arrow.down") { model.activeSheet = .import }
                .disabled(model.folder == nil)
            Button("Copy", systemImage: "doc.on.doc") { model.activeSheet = .copy }
                .disabled(model.folder == nil)
        }
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        guard model.activeSheet == nil, model.folder != nil else { return .ignored }
        switch press.key {
        case .leftArrow, .upArrow:
            model.move(by: -1)
            return .handled
        case .rightArrow, .downArrow:
            model.move(by: 1)
            return .handled
        case .delete, .deleteForward:
            model.rate(.clear)
            return .handled
        default:
            break
        }
        guard let action = RatingKeyPolicy.action(for: press.characters) else { return .ignored }
        model.rate(action)
        return .handled
    }
}

struct ImportBannerView: View {
    @Environment(CatalogModel.self) private var model
    let banner: ImportBanner

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(.blue)
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.message).fontWeight(.semibold)
                Text(banner.detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Review Import…") { model.activeSheet = .import }
                .buttonStyle(.borderedProminent)
            Button("Not Now") { model.banner = nil }
        }
        .padding(10)
        .background(.blue.opacity(0.08))
    }
}

struct StatusBar: View {
    @Environment(CatalogModel.self) private var model

    var body: some View {
        HStack {
            if let folder = model.folder {
                HStack(spacing: 4) {
                    Text(folder.path(percentEncoded: false)).lineLimit(1).truncationMode(.middle)
                    Text("· \(model.photos.count) photos · \(model.ratings.count) rated · \(model.hasSidecar.count) sidecars")
                }
            } else {
                Text("No catalog")
            }
            Spacer()
            if model.isCheckingSidecars {
                ProgressView().controlSize(.small)
                Text("Checking sidecars…")
            }
            Text("X reject · P keeper · 2–5 stars · ⌫ clear · ←→ move")
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.bar)
    }
}
