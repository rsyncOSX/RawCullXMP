import Foundation
@testable import RawCullXMPCore
import Testing
import XMPSidecarKit

struct TemporaryFolder {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory
            .appending(path: "RawCullXMPTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    func folder(_ name: String) throws -> URL {
        let folder = url.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

private func touch(_ names: [String], in folder: URL) throws {
    for name in names {
        try Data("raw bytes of \(name)".utf8).write(to: folder.appending(path: name))
    }
}

private func text(_ name: String, in folder: URL) throws -> String {
    try String(contentsOf: folder.appending(path: name), encoding: .utf8)
}

private func names(in folder: URL) throws -> [String] {
    try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
}

@Suite("Ratings and keys")
struct RatingTests {
    @Test(arguments: [
        ("x", -1), ("X", -1), ("p", 0), ("P", 0), ("0", 0), ("1", 2), ("2", 2), ("3", 3), ("t", 3), ("4", 4), ("5", 5),
    ])
    func `keys match RawCull`(key: String, value: Int) {
        #expect(RatingKeyPolicy.action(for: key)?.value == value)
    }

    @Test func `other keys do nothing`() {
        #expect(RatingKeyPolicy.action(for: "a") == nil)
        #expect(RatingKeyPolicy.action(for: "6") == nil)
    }

    @Test func `display and filter`() {
        #expect(RatingDisplay(rating: nil) == .unrated)
        #expect(RatingDisplay(rating: 1) == .unrated) // RawCull never stores 1
        #expect(RatingDisplay(rating: 0) == .keeper)
        #expect(RatingFilter.keepers.includes(0))
        #expect(!RatingFilter.keepers.includes(nil))
        #expect(RatingFilter.stars(3).includes(3))
    }

    @Test func `store persists, clears and applies states`() throws {
        let folder = try TemporaryFolder()
        let file = folder.url.appending(path: "ratings.json")
        let catalog = URL(filePath: "/Photos/owls/", directoryHint: .isDirectory)
        let store = RatingStore(fileURL: file)
        try store.updateRatings(fileNames: ["a.ARW", "b.ARW"], rating: 3, in: catalog)
        try store.updateRatings(fileNames: ["b.ARW"], rating: nil, in: catalog)
        try store.applyRatingStates(["c.ARW": 0, "a.ARW": nil] as [String: Int?], in: catalog)

        let reopened = RatingStore(fileURL: file)
        #expect(reopened.ratings(in: catalog) == ["c.ARW": 0])
    }
}

@Suite("XMP adapter")
struct AdapterTests {
    @Test(arguments: [(nil, nil), (-1, -1), (0, 1), (2, 2), (3, 3), (4, 4), (5, 5)] as [(Int?, Int?)])
    func `from RawCull to XMP`(rawCull: Int?, xmp: Int?) {
        #expect(XMPExchangeAdapter.xmpRating(fromRawCull: rawCull)?.value == xmp)
    }

    @Test(arguments: [(nil, nil), (0, nil), (-1, -1), (1, 0), (2, 2), (5, 5)] as [(Int?, Int?)])
    func `from XMP to RawCull`(xmp: Int?, rawCull: Int?) {
        #expect(XMPExchangeAdapter.rawCullRating(fromXMP: xmp.flatMap { XMPRating($0) }) == rawCull)
    }

    @Test func `every RawCull value survives a round trip`() {
        for value in [nil, -1, 0, 2, 3, 4, 5] as [Int?] {
            #expect(XMPExchangeAdapter.rawCullRating(fromXMP: XMPExchangeAdapter.xmpRating(fromRawCull: value)) == value)
        }
    }

    @Test func `rating states from results`() {
        let states = XMPExchangeAdapter.ratingStates(from: [
            XMPApplyResult(fileName: "a.ARW", outcome: .importValue(XMPRating(5))),
            XMPApplyResult(fileName: "b.ARW", outcome: .importValue(nil)),
            XMPApplyResult(fileName: "c.ARW", outcome: .importValue(XMPRating(1))),
            XMPApplyResult(fileName: "d.ARW", outcome: .written),
        ])
        #expect(states == (["a.ARW": 5, "b.ARW": nil, "c.ARW": 0] as [String: Int?]))
    }
}

/// The whole round trip the design describes, on files RawCull would list:
/// cull, export, change ratings "in Lightroom", reopen, import.
@Suite("Round trip")
struct RoundTripTests {
    let temp: TemporaryFolder
    let catalog: URL
    let store: RatingStore
    let engine: XMPExchangeEngine

    init() throws {
        temp = try TemporaryFolder()
        catalog = try temp.folder("owls_nov")
        store = RatingStore(fileURL: temp.url.appending(path: "ratings.json"))
        engine = XMPExchangeEngine(
            naming: .replaceExtension,
            store: JSONFileExchangeStateStore(fileURL: temp.url.appending(path: "xmp-exchange.json")),
        )
        try touch(["_DSC1.ARW", "_DSC2.ARW", "_DSC3.ARW", "_DSC3.JPG", "_DSC4.DNG", "_DSC5.ARW", "notes.txt"], in: catalog)
    }

    private func photos() throws -> [String] {
        try CatalogScanner.photos(in: catalog).map(\.name)
    }

    @Test func `catalog order is numeric, ignores case and is total`() {
        let names = ["_DSC10.ARW", "b.arw", "_DSC3.JPG", "_DSC2.ARW", "B.ARW", "_DSC3.ARW"]
        #expect(names.sorted(by: CatalogScanner.listsBefore) == [
            "_DSC2.ARW", "_DSC3.ARW", "_DSC3.JPG", "_DSC10.ARW", "B.ARW", "b.arw",
        ])
    }

    @Test func `the catalog lists images only`() throws {
        #expect(try photos() == ["_DSC1.ARW", "_DSC2.ARW", "_DSC3.ARW", "_DSC3.JPG", "_DSC4.DNG", "_DSC5.ARW"])
    }

    @Test func `cull, export, edit in another editor, import`() async throws {
        // 1. Cull in RawCull.
        try store.updateRatings(fileNames: ["_DSC1.ARW"], rating: 3, in: catalog)
        try store.updateRatings(fileNames: ["_DSC2.ARW"], rating: 0, in: catalog) // keeper
        try store.updateRatings(fileNames: ["_DSC3.ARW", "_DSC3.JPG"], rating: -1, in: catalog)
        try store.updateRatings(fileNames: ["_DSC4.DNG"], rating: 4, in: catalog)

        // 2. Export.
        let export = try await engine.planExport(
            folder: catalog,
            items: XMPExchangeAdapter.items(fileNames: photos(), ratings: store.ratings(in: catalog)),
        )
        let actions = Dictionary(uniqueKeysWithValues: export.entries.map { ($0.fileName, $0.action) })
        #expect(actions["_DSC1.ARW"] == .createSidecar)
        #expect(actions["_DSC2.ARW"] == .createSidecar)
        #expect(actions["_DSC3.ARW"] == .createSidecar)
        #expect(actions["_DSC3.JPG"] == .skipped(.sidecarSharedWith("_DSC3.ARW")))
        #expect(actions["_DSC4.DNG"] == .skipped(.embeddedXMPFormat))
        #expect(actions["_DSC5.ARW"] == .skipped(.noAppDecision))
        _ = await engine.apply(export).results

        #expect(try names(in: catalog).filter { $0.hasSuffix(".xmp") } == ["_DSC1.xmp", "_DSC2.xmp", "_DSC3.xmp"])
        #expect(try text("_DSC1.xmp", in: catalog).contains(#"xmp:Rating="3""#))
        #expect(try text("_DSC2.xmp", in: catalog).contains(#"xmp:Rating="1""#)) // keeper
        #expect(try text("_DSC3.xmp", in: catalog).contains(#"xmp:Rating="-1""#))

        // 3. "Lightroom": 5 stars on _DSC1, rating removed on _DSC2.
        for (name, old, new) in [("_DSC1.xmp", "3", "5"), ("_DSC2.xmp", "1", "0")] {
            let url = catalog.appending(path: name)
            let changed = try text(name, in: catalog)
                .replacingOccurrences(of: #"xmp:Rating="\#(old)""#, with: #"xmp:Rating="\#(new)""#)
            try Data(changed.utf8).write(to: url)
        }

        // 4. Reopen: the background check finds two changes.
        let items = try XMPExchangeAdapter.items(fileNames: photos(), ratings: store.ratings(in: catalog))
        let check = try await engine.planImport(folder: catalog, items: items)
        let changes = check.entries.filter {
            if case .importRating = $0.action {
                true
            } else {
                false
            }
        }
        #expect(changes.map(\.fileName) == ["_DSC1.ARW", "_DSC2.ARW"])

        // 5. Import.
        let results = await engine.apply(check).results
        let stored = try await XMPExchangeAdapter.storeImported(results, plan: check, store: store, engine: engine)
        #expect(stored == (["_DSC1.ARW": 5, "_DSC2.ARW": nil] as [String: Int?]))
        #expect(store.ratings(in: catalog) == ["_DSC1.ARW": 5, "_DSC3.ARW": -1, "_DSC3.JPG": -1, "_DSC4.DNG": 4])

        // 6. Both sides agree: nothing to import or export.
        let after = try XMPExchangeAdapter.items(fileNames: photos(), ratings: store.ratings(in: catalog))
        let recheck = try await engine.planImport(folder: catalog, items: after)
        #expect(!recheck.entries.contains {
            if case .importRating = $0.action {
                true
            } else {
                false
            }
        })
        #expect(recheck.conflicts.isEmpty)
        let reexport = try await engine.planExport(folder: catalog, items: after)
        #expect(!reexport.entries.contains { $0.action == .createSidecar || $0.action == .updateSidecar })
    }

    @Test func `unrating in RawCull clears the sidecar rating`() async throws {
        try store.updateRatings(fileNames: ["_DSC1.ARW"], rating: 3, in: catalog)
        let items = { XMPExchangeAdapter.items(fileNames: ["_DSC1.ARW"], ratings: store.ratings(in: catalog)) }
        _ = try await engine.apply(engine.planExport(folder: catalog, items: items()))

        try store.applyRatingStates(["_DSC1.ARW": nil], in: catalog)
        let plan = try await engine.planExport(folder: catalog, items: items())
        #expect(plan.entries.map(\.action) == [.clearSidecarRating])
        _ = await engine.apply(plan)
        #expect(try text("_DSC1.xmp", in: catalog).contains(#"xmp:Rating="0""#))
        #expect(try await engine.planImport(folder: catalog, items: items()).entries.map(\.action) == [.unchanged])
    }

    @Test func `a change on both sides is a conflict until resolved`() async throws {
        try store.updateRatings(fileNames: ["_DSC1.ARW"], rating: 3, in: catalog)
        let items = { XMPExchangeAdapter.items(fileNames: ["_DSC1.ARW"], ratings: store.ratings(in: catalog)) }
        _ = try await engine.apply(engine.planExport(folder: catalog, items: items()))

        try store.updateRatings(fileNames: ["_DSC1.ARW"], rating: 4, in: catalog)
        let url = catalog.appending(path: "_DSC1.xmp")
        try Data(text("_DSC1.xmp", in: catalog).replacingOccurrences(of: #""3""#, with: #""2""#).utf8).write(to: url)

        let plan = try await engine.planImport(folder: catalog, items: items())
        #expect(plan.conflicts.map(\.fileName) == ["_DSC1.ARW"])
        let results = await engine.apply(plan, resolutions: ["_DSC1.ARW": .keepSidecar]).results
        try await XMPExchangeAdapter.storeImported(results, plan: plan, store: store, engine: engine)
        #expect(store.rating(for: "_DSC1.ARW", in: catalog) == 2)
        #expect(try await engine.planImport(folder: catalog, items: items()).conflicts.isEmpty)
    }
}

/// Copying with the real `/usr/bin/rsync`, as RawCull does.
@Suite("Copy with rsync", .serialized)
struct CopyTests {
    let temp: TemporaryFolder
    let source: URL
    let destination: URL
    let engine: XMPExchangeEngine

    init() throws {
        temp = try TemporaryFolder()
        source = try temp.folder("source")
        destination = try temp.folder("destination")
        engine = XMPExchangeEngine(
            naming: .replaceExtension,
            store: JSONFileExchangeStateStore(fileURL: temp.url.appending(path: "xmp-exchange.json")),
        )
        try touch(["a.ARW", "b.ARW", "c.ARW", "d.ARW", "e.ARW"], in: source)
    }

    private let ratings = ["a.ARW": 3, "b.ARW": 0, "c.ARW": -1, "e.ARW": 5]
    private let files = ["a.ARW", "b.ARW", "c.ARW", "d.ARW", "e.ARW"]

    @Test func `tagged selection matches RawCull`() {
        #expect(CopyTask.selectedFiles(files, ratings: ratings, selection: .tagged) == ["a.ARW", "e.ARW"])
        #expect(CopyTask.selectedFiles(files, ratings: ratings, selection: .minimumRating(0))
            == ["a.ARW", "b.ARW", "c.ARW", "d.ARW", "e.ARW"].filter { (ratings[$0] ?? 0) >= 0 })
    }

    @Test func `RAW files travel with their sidecars`() async throws {
        let request = CopyRequest(source: source, destination: destination, dryRun: false)
        let outcome = try await CopyTask.run(request, files: files, ratings: ratings, engine: engine)
        guard case let .finished(report) = outcome else {
            Issue.record("expected finished, got \(outcome)")
            return
        }
        #expect(report.exitCode == 0)
        #expect(Set(report.sidecarsWritten) == ["a.ARW", "e.ARW"])
        #expect(report.fileList == ["a.ARW", "e.ARW", "a.xmp", "e.xmp"])
        #expect(try names(in: destination) == ["a.ARW", "a.xmp", "e.ARW", "e.xmp"])
        #expect(try text("e.xmp", in: destination).contains(#"xmp:Rating="5""#))
    }

    @Test func `a dry run copies and writes nothing`() async throws {
        let request = CopyRequest(source: source, destination: destination, dryRun: true)
        let outcome = try await CopyTask.run(request, files: files, ratings: ratings, engine: engine)
        guard case let .finished(report) = outcome else {
            Issue.record("expected finished")
            return
        }
        #expect(report.exitCode == 0)
        #expect(report.arguments.contains("--dry-run"))
        #expect(try names(in: destination).isEmpty)
        #expect(try !names(in: source).contains { $0.hasSuffix(".xmp") })
    }

    @Test func `without sidecars only RAW files are copied`() async throws {
        let request = CopyRequest(source: source, destination: destination, dryRun: false, copySidecars: false)
        _ = try await CopyTask.run(request, files: files, ratings: ratings, engine: engine)
        #expect(try names(in: destination) == ["a.ARW", "e.ARW"])
    }

    @Test func `a conflicting sidecar stops the copy`() async throws {
        try Data("""
        <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
        <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/" xmp:Rating="1"/></rdf:RDF></x:xmpmeta>
        """.utf8).write(to: source.appending(path: "a.xmp"))
        let request = CopyRequest(source: source, destination: destination, dryRun: false)
        let outcome = try await CopyTask.run(request, files: files, ratings: ratings, engine: engine)
        guard case let .needsExport(conflicts) = outcome else {
            Issue.record("expected needsExport, got \(outcome)")
            return
        }
        #expect(conflicts == ["a.ARW"])
        #expect(try names(in: destination).isEmpty)
    }

    @Test func `a cancelled copy writes and copies nothing`() async throws {
        let request = CopyRequest(source: source, destination: destination, dryRun: false)
        let (engine, files, ratings) = (engine, files, ratings)
        let task = Task { () async throws -> CopyOutcome in
            // Cancelled before the sidecar export starts.
            withUnsafeCurrentTask { $0?.cancel() }
            return try await CopyTask.run(request, files: files, ratings: ratings, engine: engine)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try names(in: destination).isEmpty)
        #expect(try !names(in: source).contains { $0.hasSuffix(".xmp") })
    }

    @Test func `by minimum rating 0 a cleared rating is cleared in the copied sidecar`() async throws {
        // a.ARW was exported at 3, then unrated in the app.
        _ = try await engine.apply(engine.planExport(
            folder: source,
            items: XMPExchangeAdapter.items(fileNames: ["a.ARW"], ratings: ratings),
        ))
        var cleared = ratings
        cleared["a.ARW"] = nil

        let request = CopyRequest(source: source, destination: destination, selection: .minimumRating(0), dryRun: false)
        let outcome = try await CopyTask.run(request, files: files, ratings: cleared, engine: engine)
        guard case let .finished(report) = outcome else {
            Issue.record("expected finished, got \(outcome)")
            return
        }
        #expect(report.exitCode == 0)
        #expect(report.sidecarsWritten.contains("a.ARW"))
        #expect(try text("a.xmp", in: destination).contains(#"xmp:Rating="0""#))
        // d.ARW was never rated: still no decision, so no sidecar.
        #expect(try !names(in: destination).contains("d.xmp"))
    }

    @Test func `the rsync arguments match RawCull's copy`() {
        let list = URL(filePath: "/tmp/list.list0")
        let arguments = CopyTask.arguments(
            listFile: list,
            request: CopyRequest(source: URL(filePath: "/src"), destination: URL(filePath: "/dst"), dryRun: false),
        )
        #expect(arguments == [
            "--archive", "--verbose", "--compress",
            "--from0", "--files-from=/tmp/list.list0", "--itemize-changes", "--update",
            "/src/", "/dst/",
        ])
    }
}
