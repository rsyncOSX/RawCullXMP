import AppKit
import Observation
import RawCullXMPCore
import XMPSidecarKit

enum ActiveSheet: Identifiable {
    case export
    case `import`
    case copy

    var id: Self {
        self
    }
}

struct ImportBanner: Equatable {
    let changed: Int
    let conflicts: Int
    let firstTime: Bool

    var message: String {
        if firstTime {
            return "\(changed + conflicts) photos have ratings in XMP sidecars."
        }
        return "\(changed + conflicts) photos have new ratings in their XMP sidecars."
    }

    var detail: String {
        switch (changed, conflicts) {
        case (_, 0): "\(changed) can be imported."
        case (0, _): "\(conflicts) conflict with changes made here."
        default: "\(changed) can be imported; \(conflicts) conflict with changes made here."
        }
    }
}

@Observable
final class CatalogModel {
    private(set) var folder: URL?
    private(set) var photos: [PhotoFile] = []
    private(set) var ratings: [String: Int] = [:]
    /// Photos whose sidecar exists on disk.
    private(set) var hasSidecar: Set<String> = []
    var selection: PhotoFile.ID?
    var filter: RatingFilter = .all
    var banner: ImportBanner?
    var isCheckingSidecars = false
    var activeSheet: ActiveSheet?
    var errorMessage: String?

    let store = RatingStore.defaultStore()
    let engine = XMPExchangeEngine(
        naming: .replaceExtension,
        store: JSONFileExchangeStateStore(fileURL: RawCullXMPPaths.exchangeState),
    )

    var visiblePhotos: [PhotoFile] {
        photos.filter { filter.includes(ratings[$0.name]) }
    }

    var selectedPhoto: PhotoFile? {
        photos.first { $0.id == selection }
    }

    // MARK: - Catalog

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Open Catalog"
        panel.message = "Choose a folder with RAW files. Use a copy of a shoot: XMP sidecars are written into it."
        if panel.runModal() == .OK, let url = panel.url {
            open(url)
        }
    }

    func open(_ url: URL) {
        do {
            photos = try CatalogScanner.photos(in: url)
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        folder = url
        filter = .all
        selection = photos.first?.id
        banner = nil
        refresh()
        Task { await checkSidecars() }
    }

    /// Reloads ratings and which photos have a sidecar.
    func refresh() {
        guard let folder else { return }
        ratings = store.ratings(in: folder)
        let names = photos.map(\.name)
        let assignments = SidecarAssigner.assign(names, naming: engine.naming, formats: engine.formats)
        let onDisk = Set(engine.existingSidecarNames(for: names, in: folder).map { $0.lowercased() })
        hasSidecar = Set(names.filter { name in
            if case let .owns(sidecar) = assignments[name] {
                return onDisk.contains(sidecar.lowercased())
            }
            return false
        })
    }

    /// The background check on catalog open: plan an import, apply nothing.
    func checkSidecars() async {
        guard let folder else { return }
        isCheckingSidecars = true
        defer { isCheckingSidecars = false }
        do {
            let plan = try await engine.planImport(folder: folder, items: items())
            let changed = plan.entries.count {
                if case .importRating = $0.action {
                    true
                } else {
                    false
                }
            }
            let conflicts = plan.conflicts.count
            let recorded = try await JSONFileExchangeStateStore(fileURL: RawCullXMPPaths.exchangeState)
                .load(folder: folder).records.isEmpty == false
            banner = changed + conflicts > 0
                ? ImportBanner(changed: changed, conflicts: conflicts, firstTime: !recorded)
                : nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func items(only names: [String]? = nil) -> [XMPExchangeItem] {
        XMPExchangeAdapter.items(fileNames: names ?? photos.map(\.name), ratings: ratings)
    }

    // MARK: - Rating and navigation

    func rate(_ action: RatingAction) {
        guard let folder, let photo = selectedPhoto else { return }
        do {
            try store.updateRatings(fileNames: [photo.name], rating: action.value, in: folder)
            ratings = store.ratings(in: folder)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func move(by offset: Int) {
        let list = visiblePhotos
        guard !list.isEmpty else { return }
        let index = list.firstIndex { $0.id == selection } ?? 0
        selection = list[min(max(index + offset, 0), list.count - 1)].id
    }
}
