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

    /// Finder-like order (`_DSC2` before `_DSC10`, case ignored) that does
    /// not depend on the locale. `localizedStandardCompare` was seen to
    /// order `_DSC3.JPG` before `_DSC3.ARW` now and then while other work ran
    /// in parallel, so it is not used. Names equal but for case fall back to
    /// a plain comparison, so the order is always the same.
    static func listsBefore(_ lhs: String, _ rhs: String) -> Bool {
        switch lhs.compare(rhs, options: [.numeric, .caseInsensitive]) {
        case .orderedAscending: true
        case .orderedDescending: false
        case .orderedSame: lhs < rhs
        }
    }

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
        .sorted { Self.listsBefore($0.name, $1.name) }
    }
}
