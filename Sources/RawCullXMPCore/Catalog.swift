import Foundation
import RawParserKit

public struct PhotoFile: Identifiable, Hashable, Sendable {
    public var id: String {
        name
    }

    public let name: String
    public let url: URL

    public init(name: String, url: URL) {
        self.name = name
        self.url = url
    }
}

public enum CatalogScanner {
    /// Image files RawCull would list: every RAW extension RawParserKit knows
    /// (including DNG), plus JPEG, TIFF and HEIC so RAW+JPEG pairs and
    /// embedded-XMP formats can be tested.
    public static let extensions: Set<String> = RawFormatRegistry.allExtensions
        .union(["jpg", "jpeg", "tif", "tiff", "heic"])

    /// The image files directly in `folder`, sorted by name. Sidecars and
    /// other files are left out.
    public static func photos(in folder: URL) throws -> [PhotoFile] {
        try FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants],
        )
        .filter { extensions.contains($0.pathExtension.lowercased()) }
        .map { PhotoFile(name: $0.lastPathComponent, url: $0) }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
