import Foundation

/// The decisions for every catalog, saved as JSON. A simplified copy of
/// RawCull's `CullingModel` with `SavedFiles` / `FileRecord`: one record per
/// rated file, keyed by catalog folder; a file without a record is unrated.
public final class RatingStore {
    private struct FileContents: Codable {
        var catalogs: [String: [String: Int]] = [:]
    }

    public let fileURL: URL
    private var contents = FileContents()

    public init(fileURL: URL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(FileContents.self, from: data)
        {
            contents = decoded
        }
    }

    /// `~/Library/Application Support/RawCullXMP/ratings.json`.
    public static func defaultStore() -> RatingStore {
        RatingStore(fileURL: RawCullXMPPaths.applicationSupport.appending(path: "ratings.json"))
    }

    public func ratings(in catalog: URL) -> [String: Int] {
        contents.catalogs[Self.key(catalog)] ?? [:]
    }

    public func rating(for fileName: String, in catalog: URL) -> Int? {
        ratings(in: catalog)[fileName]
    }

    /// RawCull's `updateRatings(fileNames:rating:in:)`, with nil clearing.
    public func updateRatings(fileNames: [String], rating: Int?, in catalog: URL) throws {
        var catalogRatings = ratings(in: catalog)
        for name in fileNames {
            catalogRatings[name] = rating
        }
        contents.catalogs[Self.key(catalog)] = catalogRatings
        try save()
    }

    /// RawCull's `applyRatingStates(_:in:)`: a value sets the rating, nil
    /// clears it. This is how imported XMP ratings are stored.
    public func applyRatingStates(_ states: [String: Int?], in catalog: URL) throws {
        var catalogRatings = ratings(in: catalog)
        for (name, rating) in states {
            catalogRatings[name] = rating
        }
        contents.catalogs[Self.key(catalog)] = catalogRatings
        try save()
    }

    private func save() throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true,
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(contents).write(to: fileURL, options: .atomic)
    }

    static func key(_ catalog: URL) -> String {
        catalog.standardizedFileURL.path(percentEncoded: false)
    }
}

public enum RawCullXMPPaths {
    public static var applicationSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appending(path: "RawCullXMP", directoryHint: .isDirectory)
    }

    /// The XMPSidecarKit exchange state, separate from the ratings, as planned
    /// for RawCull.
    public static var exchangeState: URL {
        applicationSupport.appending(path: "xmp-exchange.json")
    }
}
