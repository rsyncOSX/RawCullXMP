import Foundation
import XMPSidecarKit

/// Copies rated RAW files with their sidecars, the way RawCull's
/// `ExecuteCopyFiles` does: a NUL-separated file list passed to rsync with
/// `--from0 --files-from`, plus `--itemize-changes --update`.
public struct CopyRequest: Sendable {
    public enum Selection: Sendable, Equatable {
        /// RawCull's "Tagged files": 2 stars or more.
        case tagged
        /// RawCull's "By minimum rating" (unrated counts as 0).
        case minimumRating(Int)
    }

    public var source: URL
    public var destination: URL
    public var selection: Selection
    public var dryRun: Bool
    public var copySidecars: Bool
    public var writeSidecarsFirst: Bool

    public init(
        source: URL,
        destination: URL,
        selection: Selection = .tagged,
        dryRun: Bool = true,
        copySidecars: Bool = true,
        writeSidecarsFirst: Bool = true,
    ) {
        self.source = source
        self.destination = destination
        self.selection = selection
        self.dryRun = dryRun
        self.copySidecars = copySidecars
        self.writeSidecarsFirst = writeSidecarsFirst
    }
}

public enum CopyOutcome: Sendable {
    /// Writing sidecars first found files that need a decision. Nothing was
    /// copied; open the export preview.
    case needsExport(conflicts: [String])
    case nothingToCopy
    case finished(CopyReport)
}

public struct CopyReport: Sendable {
    public let fileList: [String]
    public let sidecarsWritten: [String]
    public let arguments: [String]
    public let exitCode: Int32
    public let output: [String]
}

public enum CopyTask {
    public static let rsync = URL(filePath: "/usr/bin/rsync")

    /// RawCull's `extractTaggedfilenames` / `extractRatedfilenames`, applied
    /// to the catalog's files in order.
    public static func selectedFiles(_ files: [String], ratings: [String: Int], selection: CopyRequest.Selection) -> [String] {
        switch selection {
        case .tagged:
            files.filter { (ratings[$0] ?? 0) >= 2 }
        case let .minimumRating(minimum):
            files.filter { (ratings[$0] ?? 0) >= minimum }
        }
    }

    public static func arguments(listFile: URL, request: CopyRequest) -> [String] {
        var arguments = ["--archive", "--verbose", "--compress"]
        if request.dryRun {
            arguments.append("--dry-run")
        }
        arguments += [
            "--from0",
            "--files-from=" + listFile.path(percentEncoded: false),
            "--itemize-changes",
            "--update",
            request.source.path(percentEncoded: false) + "/",
            request.destination.path(percentEncoded: false) + "/",
        ]
        return arguments
    }

    public static func run(
        _ request: CopyRequest,
        files: [String],
        ratings: [String: Int],
        engine: XMPExchangeEngine,
    ) async throws -> CopyOutcome {
        let selected = selectedFiles(files, ratings: ratings, selection: request.selection)
        guard !selected.isEmpty else { return .nothingToCopy }

        // a. Write changed ratings to sidecars. Only create and update run
        //    without asking; anything needing a decision stops the copy.
        var written: [String] = []
        if request.writeSidecarsFirst, !request.dryRun {
            let plan = try await engine.planExport(
                folder: request.source,
                items: XMPExchangeAdapter.items(fileNames: selected, ratings: ratings),
            )
            let blocking = plan.entries.filter { entry in
                entry.action == .conflict || entry.action == .skipped(.sidecarNewer)
            }
            if !blocking.isEmpty {
                return .needsExport(conflicts: blocking.map(\.fileName))
            }
            let outcome = await engine.apply(plan)
            // Stopped between files: never copy a half-exported selection.
            if outcome.wasCancelled {
                throw CancellationError()
            }
            written = outcome.results.filter { $0.outcome == .written }.map(\.fileName)
        }

        // b. The file list: RAW names plus the sidecars that exist for them.
        var list = selected
        if request.copySidecars {
            list += engine.existingSidecarNames(for: selected, in: request.source)
        }
        let listFile = try writeFileList(list)
        defer { try? FileManager.default.removeItem(at: listFile) }

        // c. One rsync run copies both.
        let arguments = arguments(listFile: listFile, request: request)
        let (exitCode, output) = try await execute(arguments)
        return .finished(CopyReport(
            fileList: list,
            sidecarsWritten: written,
            arguments: arguments,
            exitCode: exitCode,
            output: output,
        ))
    }

    /// RawCull's `writeincludefilelist`: names separated by NUL bytes.
    static func writeFileList(_ names: [String]) throws -> URL {
        let folder = RawCullXMPPaths.applicationSupport.appending(path: "CopyLists", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "copyfilelist-\(UUID().uuidString).list0")
        var data = Data()
        for name in names {
            data.append(Data(name.utf8))
            data.append(0)
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    static func execute(_ arguments: [String]) async throws -> (Int32, [String]) {
        try await Task.detached {
            let process = Process()
            process.executableURL = rsync
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            // Read to EOF before waiting, so a full pipe cannot block rsync.
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let lines = String(bytes: data, encoding: .utf8)?
                .components(separatedBy: .newlines)
                .filter { !$0.isEmpty } ?? []
            return (process.terminationStatus, lines)
        }.value
    }
}
