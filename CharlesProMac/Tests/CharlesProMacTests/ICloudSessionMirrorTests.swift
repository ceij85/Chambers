import CharlesProMacCore
import Foundation
import Testing

@Suite("iCloud Drive Session Mirror")
struct ICloudSessionMirrorTests {
    private func makeTempFixtureDirs() throws -> (root: URL, sourceDir: URL, cloudDocsRoot: URL) {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMirrorTests-\(UUID().uuidString)", isDirectory: true)
        let sourceDir = base.appendingPathComponent("saved_sessions", isDirectory: true)
        let cloudDocsRoot = base.appendingPathComponent("CloudDocs", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cloudDocsRoot, withIntermediateDirectories: true)
        return (base, sourceDir, cloudDocsRoot)
    }

    private func makeSampleJSON(recordId: String, sourceTitle: String, notes: String?) throws -> Data {
        var dict: [String: Any] = [
            "record_id": recordId,
            "created_at": "2026-11-22T05:30:00Z",
            "course_name": "Torts",
            "policy_mode": "STUDY_ONLY",
            "source_title": sourceTitle,
            "source_sha256": "abc123def456"
        ]
        if let notes {
            dict["student_notes"] = notes
        }
        return try JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys])
    }

    @Test("Builds clean iOS-Files-friendly deterministic filenames")
    func mirrorFilenameSanitization() {
        let name = ICloudSessionMirror.mirrorFilename(
            sourceTitle: "Palsgraf v. Long Island R.R.: Part 1/2.pdf",
            recordId: "palsgraf_20261122_010203"
        )
        #expect(name == "Palsgraf_v._Long_Island_R.R._Part_1_2__palsgraf_20261122_010203.json")

        let fallback = ICloudSessionMirror.mirrorFilename(sourceTitle: nil, recordId: "rec_123")
        #expect(fallback == "rec_123.json")

        let longTitle = String(repeating: "ConstitutionalLaw", count: 8) + ".md"
        let truncated = ICloudSessionMirror.mirrorFilename(sourceTitle: longTitle, recordId: "conlaw_1")
        #expect(truncated.hasSuffix("__conlaw_1.json"))
        #expect(truncated.count <= 56 + 2 + "conlaw_1".count + 5)
    }

    @Test("Mirrors sessions atomically, skips unchanged files, and updates in-place without duplicates")
    func mirrorAllSessionsWritesAndSkipsUnchanged() throws {
        let (root, sourceDir, fakeCloudDocsRoot) = try makeTempFixtureDirs()
        defer { try? FileManager.default.removeItem(at: root) }

        let rec1 = try makeSampleJSON(recordId: "palsgraf_01", sourceTitle: "Palsgraf v. Long Island RR.pdf", notes: nil)
        let rec2 = try makeSampleJSON(recordId: "brown_02", sourceTitle: "Brown v. Board of Education.pdf", notes: "Equal Protection")

        let file1 = sourceDir.appendingPathComponent("palsgraf_01.json")
        let file2 = sourceDir.appendingPathComponent("brown_02.json")
        try rec1.write(to: file1)
        try rec2.write(to: file2)

        let mirror = ICloudSessionMirror(cloudDocsRoot: fakeCloudDocsRoot)
        let first = try mirror.mirrorAllSessions(from: sourceDir)

        #expect(first.writtenCount == 2)
        #expect(first.unchangedCount == 0)
        #expect(first.totalActiveCount == 2)
        #expect(first.errors.isEmpty)

        let expected1 = mirror.mirrorDirectory.appendingPathComponent("Palsgraf_v._Long_Island_RR__palsgraf_01.json")
        let expected2 = mirror.mirrorDirectory.appendingPathComponent("Brown_v._Board_of_Education__brown_02.json")
        #expect(FileManager.default.fileExists(atPath: expected1.path))
        #expect(FileManager.default.fileExists(atPath: expected2.path))
        #expect(try Data(contentsOf: expected1) == rec1)
        #expect(try Data(contentsOf: expected2) == rec2)

        // Second pass with no changes should skip rewriting both files
        let second = try mirror.mirrorAllSessions(from: sourceDir)
        #expect(second.writtenCount == 0)
        #expect(second.unchangedCount == 2)

        // Updating student_notes on rec1 should overwrite in-place with zero duplicates
        let updatedRec1 = try makeSampleJSON(
            recordId: "palsgraf_01",
            sourceTitle: "Palsgraf v. Long Island RR.pdf",
            notes: "Cardozo foreseeable plaintiff zone of danger."
        )
        try updatedRec1.write(to: file1)

        let third = try mirror.mirrorAllSessions(from: sourceDir)
        #expect(third.writtenCount == 1)
        #expect(third.unchangedCount == 1)
        #expect(try Data(contentsOf: expected1) == updatedRec1)

        let mirroredFiles = try FileManager.default.contentsOfDirectory(
            at: mirror.mirrorDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "json" }
        #expect(mirroredFiles.count == 2)
    }

    @Test("Archives single and all mirrored sessions into Sessions/archived")
    func archiveSingleAndAllMirroredSessions() throws {
        let (root, sourceDir, fakeCloudDocsRoot) = try makeTempFixtureDirs()
        defer { try? FileManager.default.removeItem(at: root) }

        let rec1 = try makeSampleJSON(recordId: "warner_01", sourceTitle: "Warner.pdf", notes: nil)
        let rec2 = try makeSampleJSON(recordId: "palsgraf_02", sourceTitle: "Palsgraf.pdf", notes: nil)
        try rec1.write(to: sourceDir.appendingPathComponent("warner_01.json"))
        try rec2.write(to: sourceDir.appendingPathComponent("palsgraf_02.json"))

        let mirror = ICloudSessionMirror(cloudDocsRoot: fakeCloudDocsRoot)
        _ = try mirror.mirrorAllSessions(from: sourceDir)

        let movedSingle = try mirror.archiveMirroredSession(recordId: "warner_01")
        #expect(movedSingle == 1)
        #expect(!FileManager.default.fileExists(atPath: mirror.mirrorDirectory.appendingPathComponent("Warner__warner_01.json").path))
        #expect(FileManager.default.fileExists(atPath: mirror.archiveDirectory.appendingPathComponent("Warner__warner_01.json").path))
        #expect(FileManager.default.fileExists(atPath: mirror.mirrorDirectory.appendingPathComponent("Palsgraf__palsgraf_02.json").path))

        let movedRest = try mirror.archiveAllMirroredSessions()
        #expect(movedRest == 1)
        #expect(FileManager.default.fileExists(atPath: mirror.archiveDirectory.appendingPathComponent("Palsgraf__palsgraf_02.json").path))
    }

    @Test("Reports corrupt JSON without blocking valid sessions")
    func invalidJSONIsReportedWithoutBlockingValidSessions() throws {
        let (root, sourceDir, fakeCloudDocsRoot) = try makeTempFixtureDirs()
        defer { try? FileManager.default.removeItem(at: root) }

        let valid = try makeSampleJSON(recordId: "valid_01", sourceTitle: "Valid Case.pdf", notes: nil)
        try valid.write(to: sourceDir.appendingPathComponent("valid_01.json"))
        try Data("{not valid json".utf8).write(to: sourceDir.appendingPathComponent("corrupt.json"))

        let mirror = ICloudSessionMirror(cloudDocsRoot: fakeCloudDocsRoot)
        let summary = try mirror.mirrorAllSessions(from: sourceDir)

        #expect(summary.writtenCount == 1)
        #expect(summary.errors.count == 1)
    }

    @Test("Throws clear error when iCloud Drive root is unavailable")
    func unavailableICloudDriveThrowsClearError() throws {
        let (root, sourceDir, _) = try makeTempFixtureDirs()
        defer { try? FileManager.default.removeItem(at: root) }

        let missingRoot = root.appendingPathComponent("NonExistentCloudDocs", isDirectory: true)
        let mirror = ICloudSessionMirror(cloudDocsRoot: missingRoot)
        #expect(!mirror.isICloudDriveAvailable)

        #expect(throws: ICloudMirrorError.iCloudDriveUnavailable(missingRoot)) {
            try mirror.mirrorAllSessions(from: sourceDir)
        }
    }
}
