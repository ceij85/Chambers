import Foundation

// MARK: - iCloud Drive Session Mirroring
// Automatically mirrors active Deferred Learning session `.json` files from local
// `saved_sessions/` into `iCloud Drive/CharlesPro/Sessions` using atomic writes and
// human-readable filenames so iPhone Duo and iPad can import Mac briefs cleanly via Files.

public struct ICloudMirrorSummary: Equatable, Sendable {
    public let destinationDirectory: URL
    public let writtenCount: Int
    public let unchangedCount: Int
    public let totalActiveCount: Int
    public let errors: [String]
    public let timestamp: Date

    public init(
        destinationDirectory: URL,
        writtenCount: Int,
        unchangedCount: Int,
        totalActiveCount: Int,
        errors: [String] = [],
        timestamp: Date = Date()
    ) {
        self.destinationDirectory = destinationDirectory
        self.writtenCount = writtenCount
        self.unchangedCount = unchangedCount
        self.totalActiveCount = totalActiveCount
        self.errors = errors
        self.timestamp = timestamp
    }
}

public enum ICloudMirrorError: LocalizedError, Equatable {
    case iCloudDriveUnavailable(URL)
    case invalidSessionJSON(String)

    public var errorDescription: String? {
        switch self {
        case .iCloudDriveUnavailable(let root):
            return "iCloud Drive folder not found at \(root.path). Sign in to iCloud Drive in System Settings."
        case .invalidSessionJSON(let name):
            return "Skipped invalid session JSON: \(name)"
        }
    }
}

public struct ICloudSessionMirror {
    public static let cloudDocsRelativePath = "Library/Mobile Documents/com~apple~CloudDocs"
    public static let mirrorSubpath = "CharlesPro/Sessions"

    private let fileManager: FileManager
    private let cloudDocsRoot: URL

    public init(
        fileManager: FileManager = .default,
        cloudDocsRoot: URL? = nil
    ) {
        self.fileManager = fileManager
        self.cloudDocsRoot = cloudDocsRoot
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent(
                Self.cloudDocsRelativePath,
                isDirectory: true
            )
    }

    public var mirrorDirectory: URL {
        cloudDocsRoot.appendingPathComponent(Self.mirrorSubpath, isDirectory: true)
    }

    public var archiveDirectory: URL {
        mirrorDirectory.appendingPathComponent("archived", isDirectory: true)
    }

    public var isICloudDriveAvailable: Bool {
        var isDir: ObjCBool = false
        return fileManager.fileExists(atPath: cloudDocsRoot.path, isDirectory: &isDir) && isDir.boolValue
    }

    /// Builds a clean, iOS-Files-friendly deterministic filename:
    /// `<SanitizedSourceTitle>__<recordId>.json`
    /// Preserving `__<recordId>.json` guarantees uniqueness and in-place atomic updates
    /// whenever student notes or Socratic history change on the same session.
    public static func mirrorFilename(sourceTitle: String?, recordId: String) -> String {
        let cleanId = sanitizeComponent(recordId, maxLength: 64)
        let fallbackId = cleanId.isEmpty ? "session" : cleanId

        guard let rawTitle = sourceTitle?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawTitle.isEmpty else {
            return "\(fallbackId).json"
        }

        let stripped = stripCommonDocumentExtension(rawTitle)
        let cleanTitle = sanitizeComponent(stripped, maxLength: 56)
        if cleanTitle.isEmpty || cleanTitle.lowercased() == fallbackId.lowercased() {
            return "\(fallbackId).json"
        }
        return "\(cleanTitle)__\(fallbackId).json"
    }

    /// Mirrors all top-level `.json` session files from `sourceDirectory` into `mirrorDirectory`.
    /// Skips rewriting files whose bytes are already identical so iCloud Drive does not re-upload unchanged briefs.
    @discardableResult
    public func mirrorAllSessions(from sourceDirectory: URL) throws -> ICloudMirrorSummary {
        guard isICloudDriveAvailable else {
            throw ICloudMirrorError.iCloudDriveUnavailable(cloudDocsRoot)
        }

        try fileManager.createDirectory(at: mirrorDirectory, withIntermediateDirectories: true)

        let sourceFiles: [URL]
        if fileManager.fileExists(atPath: sourceDirectory.path) {
            sourceFiles = try fileManager.contentsOfDirectory(
                at: sourceDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ).filter { $0.pathExtension.lowercased() == "json" }
        } else {
            sourceFiles = []
        }

        var written = 0
        var unchanged = 0
        var errors: [String] = []

        for file in sourceFiles {
            do {
                let didWrite = try mirrorSingleFileUnchecked(sourceFileURL: file)
                if didWrite {
                    written += 1
                } else {
                    unchanged += 1
                }
            } catch {
                errors.append("\(file.lastPathComponent): \(error.localizedDescription)")
            }
        }

        return ICloudMirrorSummary(
            destinationDirectory: mirrorDirectory,
            writtenCount: written,
            unchangedCount: unchanged,
            totalActiveCount: written + unchanged,
            errors: errors,
            timestamp: Date()
        )
    }

    /// Mirrors a single session `.json` file into `mirrorDirectory`.
    /// Returns `true` if the file was written/updated, `false` if already identical.
    @discardableResult
    public func mirrorSession(at sourceFileURL: URL) throws -> Bool {
        guard isICloudDriveAvailable else {
            throw ICloudMirrorError.iCloudDriveUnavailable(cloudDocsRoot)
        }
        try fileManager.createDirectory(at: mirrorDirectory, withIntermediateDirectories: true)
        return try mirrorSingleFileUnchecked(sourceFileURL: sourceFileURL)
    }

    /// Moves any mirrored `.json` file matching `recordId` into `Sessions/archived/`.
    @discardableResult
    public func archiveMirroredSession(recordId: String) throws -> Int {
        guard isICloudDriveAvailable,
              fileManager.fileExists(atPath: mirrorDirectory.path) else {
            return 0
        }

        let files = try fileManager.contentsOfDirectory(
            at: mirrorDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension.lowercased() == "json" }

        let matching = files.filter { matchesRecordId($0, recordId: recordId) }
        guard !matching.isEmpty else { return 0 }

        try fileManager.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
        var moved = 0
        for file in matching {
            let target = archiveDirectory.appendingPathComponent(file.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.moveItem(at: file, to: target)
            moved += 1
        }
        return moved
    }

    /// Moves all active mirrored `.json` files into `Sessions/archived/`.
    @discardableResult
    public func archiveAllMirroredSessions() throws -> Int {
        guard isICloudDriveAvailable,
              fileManager.fileExists(atPath: mirrorDirectory.path) else {
            return 0
        }

        let files = try fileManager.contentsOfDirectory(
            at: mirrorDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension.lowercased() == "json" }

        guard !files.isEmpty else { return 0 }

        try fileManager.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
        var moved = 0
        for file in files {
            let target = archiveDirectory.appendingPathComponent(file.lastPathComponent)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.moveItem(at: file, to: target)
            moved += 1
        }
        return moved
    }

    // MARK: - Internal Helpers

    private func mirrorSingleFileUnchecked(sourceFileURL: URL) throws -> Bool {
        let data = try Data(contentsOf: sourceFileURL)
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let recordId = obj["record_id"] as? String,
              !recordId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ICloudMirrorError.invalidSessionJSON(sourceFileURL.lastPathComponent)
        }

        let sourceTitle = obj["source_title"] as? String
        let targetFilename = Self.mirrorFilename(sourceTitle: sourceTitle, recordId: recordId)
        let destinationURL = mirrorDirectory.appendingPathComponent(targetFilename)

        // Clean up any stale filename variant for the same recordId (e.g. if title changed).
        if let existingFiles = try? fileManager.contentsOfDirectory(
            at: mirrorDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for candidate in existingFiles
                where candidate.pathExtension.lowercased() == "json"
                && candidate.lastPathComponent != targetFilename
                && matchesRecordId(candidate, recordId: recordId) {
                try? fileManager.removeItem(at: candidate)
            }
        }

        if fileManager.fileExists(atPath: destinationURL.path),
           let existingData = try? Data(contentsOf: destinationURL),
           existingData == data {
            return false
        }

        try data.write(to: destinationURL, options: .atomic)
        return true
    }

    private func matchesRecordId(_ fileURL: URL, recordId: String) -> Bool {
        let name = fileURL.lastPathComponent
        let cleanId = Self.sanitizeComponent(recordId, maxLength: 64)
        return name == "\(recordId).json"
            || name == "\(cleanId).json"
            || name.hasSuffix("__\(recordId).json")
            || name.hasSuffix("__\(cleanId).json")
    }

    private static func stripCommonDocumentExtension(_ title: String) -> String {
        let lowered = title.lowercased()
        for ext in [".pdf", ".txt", ".md", ".markdown", ".json"] {
            if lowered.hasSuffix(ext) {
                return String(title.dropLast(ext.count))
            }
        }
        return title
    }

    private static func sanitizeComponent(_ raw: String, maxLength: Int) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\?*\"<>|\n\r\t")
        let replaced = raw.unicodeScalars.map { scalar -> Character in
            if forbidden.contains(scalar) || CharacterSet.whitespaces.contains(scalar) {
                return "_"
            }
            return Character(scalar)
        }
        var collapsed = String(replaced)
            .replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_. "))

        if collapsed.count > maxLength {
            collapsed = String(collapsed.prefix(maxLength))
                .trimmingCharacters(in: CharacterSet(charactersIn: "_. "))
        }
        return collapsed
    }
}
