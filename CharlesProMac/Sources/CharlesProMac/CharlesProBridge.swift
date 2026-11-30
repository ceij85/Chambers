import AppKit
import CharlesProMacCore
import Foundation
import UniformTypeIdentifiers

struct FailedRunNotice: Equatable {
    let sourceFileName: String
    let courseName: String
    let engineLabel: String
    let errorMessage: String
    let timestamp: Date
}

@MainActor
final class CharlesProStore: ObservableObject {
    @Published var records: [DeferredLearningRecord] = []
    @Published var selectedRecordId: String?
    @Published var activeStage: WorkspaceStage = .doStage

    // Intake controls
    @Published var selectedSourceURL: URL?
    @Published var courseName: String = ""
    @Published var policyMode: CoursePolicyMode = .studyOnly
    @Published var engineOption: LocalEngineOption = .offline
    @Published var startPageText: String = ""
    @Published var endPageText: String = ""

    // Direct Ask Charles controls
    @Published var directPrompt: String = ""
    @Published var includeActiveCaseContext: Bool = true
    @Published var directMessages: [DirectDeskMessage] = []

    // Execution & failure isolation state
    @Published var isRunning: Bool = false
    @Published var statusLine: String = "Ready — offline-first local mode"
    @Published var errorBanner: String?
    @Published var failedRun: FailedRunNotice?

    // Socratic draft answers keyed by question_id
    @Published var draftAnswers: [String: String] = [:]
    // Student interpretation drafts keyed by record_id
    @Published var draftNotes: [String: String] = [:]
    @Published var showTechnicalDetails: Bool = false

    // Automatic iCloud Drive .json mirroring for iPhone Duo / iPad sync
    @Published var iCloudMirrorEnabled: Bool = true
    @Published var iCloudMirrorAvailable: Bool = false
    @Published var iCloudMirrorStatusText: String = "Checking iCloud Drive..."

    // Living Subject Outlines (synthesized automatically by Subject tag)
    @Published var subjectOutlines: [LivingSubjectOutline] = []
    @Published var selectedOutlineSubjectId: String? = nil

    private let iCloudMirror = ICloudSessionMirror()
    private static let iCloudMirrorEnabledKey = "charles_pro_icloud_mirror_enabled_v1"

    var selectedOutline: LivingSubjectOutline? {
        subjectOutlines.first(where: { $0.id == selectedOutlineSubjectId }) ?? subjectOutlines.first
    }

    var directAskPolicyDecision: CoursePolicyDecision {
        let caseAssociated = includeActiveCaseContext && selectedRecord != nil
        return CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: selectedRecord?.policyMode,
            workspacePolicy: policyMode,
            isCaseAssociated: caseAssociated,
            contextLabel: caseAssociated ? selectedRecord?.sourceTitle : (courseName.isEmpty ? nil : courseName)
        )
    }

    func socraticPolicyDecision(for record: DeferredLearningRecord?) -> CoursePolicyDecision {
        CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: record?.policyMode,
            workspacePolicy: policyMode,
            isCaseAssociated: record != nil,
            contextLabel: record?.sourceTitle
        )
    }

    var analysisPolicyDecision: CoursePolicyDecision {
        CoursePolicyGate.evaluate(
            action: .caseAnalysis,
            activeRecordPolicyRaw: nil,
            workspacePolicy: policyMode,
            isCaseAssociated: false,
            contextLabel: courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General Study" : courseName
        )
    }

    func updateSelectedRecordPolicy(_ newPolicy: CoursePolicyMode) {
        guard let record = selectedRecord else { return }
        isRunning = true
        statusLine = "Updating course policy for \(record.sourceTitle)..."
        errorBanner = nil

        let repo = repoRoot
        let recId = record.recordId
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            let args = [
                "-m", "charles_pro.cli",
                "--policy-record", recId,
                "--policy", newPolicy.rawValue
            ]
            let result = Self.executeCLI(
                pythonPath: "/usr/bin/python3",
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 {
                    self.refreshSavedSessions()
                    self.selectedRecordId = recId
                    self.statusLine = "Course policy updated to \(newPolicy.label)."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Could not update course policy." : msg
                }
            }
        }
    }

    func saveStudentNote(for recordId: String) {
        let noteText = draftNotes[recordId] ?? selectedRecord?.studentNotes ?? ""
        isRunning = true
        statusLine = "Saving your interpretation..."
        errorBanner = nil

        let repo = repoRoot
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            let args = [
                "-m", "charles_pro.cli",
                "--note-record", recordId,
                "--student-note", noteText
            ]
            let result = Self.executeCLI(
                pythonPath: "/usr/bin/python3",
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 {
                    self.refreshSavedSessions()
                    self.selectedRecordId = recordId
                    self.statusLine = "Your interpretation was saved to this session."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Could not save your interpretation." : msg
                }
            }
        }
    }

    func exportSelectedAnalysis() {
        guard let record = selectedRecord else { return }
        let panel = NSSavePanel()
        panel.title = "Save Analysis to Folder"
        panel.message = "Save this grounded brief, your interpretation, and Teach/Challenge notes as Markdown."
        let safeName = record.sourceTitle
            .replacingOccurrences(of: ".pdf", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".txt", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "\(safeName)_CharlesPro_Analysis.md"
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]

        let defaultDocs = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/CharlesPro_Analyses", isDirectory: true)
        try? FileManager.default.createDirectory(at: defaultDocs, withIntermediateDirectories: true)
        panel.directoryURL = defaultDocs

        if panel.runModal() == .OK, let dest = panel.url {
            let markdown = Self.formatAnalysisMarkdown(record)
            do {
                try markdown.write(to: dest, atomically: true, encoding: .utf8)
                statusLine = "Saved analysis to \(dest.lastPathComponent)"
                errorBanner = nil
            } catch {
                errorBanner = "Could not save analysis: \(error.localizedDescription)"
            }
        }
    }

    func copySelectedAnalysis() {
        guard let record = selectedRecord else { return }
        let formatted = Self.formatAnalysisForWordProcessor(record)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(formatted, forType: .string)
        statusLine = "Copied clean brief to clipboard — ready to paste into Pages."
    }

    private static func formatAnalysisForWordProcessor(_ rec: DeferredLearningRecord) -> String {
        var lines: [String] = []
        lines.append(rec.sourceTitle)
        lines.append("Subject: \(rec.courseName.isEmpty ? "General Study" : rec.courseName) | Engine: \(rec.analysis.engineUsed)")
        lines.append("Source SHA-256: \(rec.sourceSha256.prefix(12)) | Quotes Auto-Matched: \(rec.verification.citationsVerifiedCount)/\(rec.verification.citationsTotalCount)")
        lines.append("")

        if let notes = rec.studentNotes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("YOUR INTERPRETATION & NOTES")
            lines.append(notes)
            lines.append("")
        }

        lines.append("CASE BRIEF (IRAC)")
        for key in ["facts", "issue", "rule", "application", "conclusion"] {
            if let text = rec.analysis.irac[key], !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                lines.append("\(key.uppercased()):")
                lines.append(text)
                lines.append("")
            }
        }

        if !rec.analysis.verifiedFacts.isEmpty {
            lines.append("VERIFIED FACTS")
            rec.analysis.verifiedFacts.forEach { lines.append("• \($0)") }
            lines.append("")
        }
        if !rec.analysis.inferences.isEmpty {
            lines.append("LEGAL INFERENCES")
            rec.analysis.inferences.forEach { lines.append("• \($0)") }
            lines.append("")
        }
        if !rec.analysis.uncertainties.isEmpty {
            lines.append("RECORD UNCERTAINTIES")
            rec.analysis.uncertainties.forEach { lines.append("• \($0)") }
            lines.append("")
        }

        lines.append("DOCTRINAL OVERVIEW & CONTROLLING PRINCIPLES")
        lines.append(rec.teachingSession.overview.replacingOccurrences(of: "*", with: ""))
        for p in rec.teachingSession.controllingPrinciples {
            lines.append("• \(p.replacingOccurrences(of: "*", with: ""))")
        }

        let unverifiedCites = rec.verification.citationResults.filter { !$0.verified }
        if !unverifiedCites.isEmpty {
            lines.append("")
            lines.append("DIRECT READING CHECK — WHERE TO LOOK IN THE PDF")
            for cite in unverifiedCites {
                lines.append("• p. \(cite.claimedPage) (\(cite.claimedSpeaker)): Read directly to confirm — \"\(cite.quote)\"")
            }
        }
        return lines.joined(separator: "\n")
    }

    func archiveDeferredQueue() {
        let fm = FileManager.default
        let archiveDir = sessionsDirectory.appendingPathComponent("archived", isDirectory: true)
        do {
            try fm.createDirectory(at: archiveDir, withIntermediateDirectories: true)
            let files = try fm.contentsOfDirectory(at: sessionsDirectory, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension.lowercased() == "json" }
            for file in files {
                let target = archiveDir.appendingPathComponent(file.lastPathComponent)
                if fm.fileExists(atPath: target.path) {
                    try fm.removeItem(at: target)
                }
                try fm.moveItem(at: file, to: target)
            }
            if iCloudMirrorEnabled {
                _ = try? iCloudMirror.archiveAllMirroredSessions()
            }
            self.records = []
            self.selectedRecordId = nil
            self.failedRun = nil
            rebuildSubjectOutlines()
            if iCloudMirrorEnabled {
                syncSessionsToICloudDrive(userInitiated: false)
            }
            self.statusLine = "Queue cleared (archived \(files.count) session(s) safely in saved_sessions/archived)."
        } catch {
            self.errorBanner = "Could not clear queue: \(error.localizedDescription)"
        }
    }

    func archiveSingleRecord(_ recordId: String) {
        let fm = FileManager.default
        let src = sessionsDirectory.appendingPathComponent("\(recordId).json")
        let archiveDir = sessionsDirectory.appendingPathComponent("archived", isDirectory: true)
        do {
            try fm.createDirectory(at: archiveDir, withIntermediateDirectories: true)
            let dst = archiveDir.appendingPathComponent("\(recordId).json")
            if fm.fileExists(atPath: dst.path) {
                try fm.removeItem(at: dst)
            }
            if fm.fileExists(atPath: src.path) {
                try fm.moveItem(at: src, to: dst)
            }
            if iCloudMirrorEnabled {
                _ = try? iCloudMirror.archiveMirroredSession(recordId: recordId)
            }
            if selectedRecordId == recordId {
                selectedRecordId = nil
            }
            refreshSavedSessions()
            statusLine = "Moved session to archived folder."
        } catch {
            errorBanner = "Could not archive session: \(error.localizedDescription)"
        }
    }

    private static func formatAnalysisMarkdown(_ rec: DeferredLearningRecord) -> String {
        var lines: [String] = []
        lines.append("# \(rec.sourceTitle)")
        lines.append("")
        lines.append("- **Subject / Course:** \(rec.courseName)")
        lines.append("- **Policy Mode:** \(rec.policyMode)")
        lines.append("- **Engine:** \(rec.analysis.engineUsed)")
        lines.append("- **Source SHA-256:** `\(rec.sourceSha256)`")
        lines.append("- **Auto-Matched Quotes:** \(rec.verification.citationsVerifiedCount)/\(rec.verification.citationsTotalCount)")
        lines.append("")
        if let notes = rec.studentNotes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("## Your Interpretation & Notes")
            lines.append(notes)
            lines.append("")
        }
        lines.append("## IRAC Analysis")
        for key in ["facts", "issue", "rule", "application", "conclusion"] {
            if let text = rec.analysis.irac[key], !text.isEmpty {
                lines.append("### \(key.capitalized)")
                lines.append(text)
                lines.append("")
            }
        }
        if !rec.analysis.verifiedFacts.isEmpty {
            lines.append("## Verified Facts")
            rec.analysis.verifiedFacts.forEach { lines.append("- \($0)") }
            lines.append("")
        }
        if !rec.analysis.inferences.isEmpty {
            lines.append("## Legal Inferences")
            rec.analysis.inferences.forEach { lines.append("- \($0)") }
            lines.append("")
        }
        if !rec.analysis.uncertainties.isEmpty {
            lines.append("## Record Uncertainties")
            rec.analysis.uncertainties.forEach { lines.append("- \($0)") }
            lines.append("")
        }
        lines.append("## Doctrinal Overview & Controlling Principles")
        lines.append(rec.teachingSession.overview)
        lines.append("")
        for p in rec.teachingSession.controllingPrinciples {
            lines.append("- \(p)")
        }
        let unverifiedCites = rec.verification.citationResults.filter { !$0.verified }
        if !unverifiedCites.isEmpty {
            lines.append("")
            lines.append("## Direct Reading Check — Where to Look in the PDF")
            for cite in unverifiedCites {
                lines.append("- **p. \(cite.claimedPage) (\(cite.claimedSpeaker)):** Read directly to confirm — \"\(cite.quote)\"")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    let repoRoot: URL
    let labPythonPath = "/Users/cj/Documents/CharlesSaturdayLab/.venv/bin/python"
    let labHFCachePath = "/Users/cj/Documents/CharlesSaturdayLab/cache/huggingface"

    var selectedRecord: DeferredLearningRecord? {
        records.first(where: { $0.recordId == selectedRecordId })
    }

    init() {
        self.repoRoot = Self.locateRepoRoot()
        if UserDefaults.standard.object(forKey: Self.iCloudMirrorEnabledKey) != nil {
            self.iCloudMirrorEnabled = UserDefaults.standard.bool(forKey: Self.iCloudMirrorEnabledKey)
        } else {
            self.iCloudMirrorEnabled = true
        }
        self.iCloudMirrorAvailable = iCloudMirror.isICloudDriveAvailable
        refreshSavedSessions()
        if !iCloudMirrorEnabled {
            iCloudMirrorStatusText = "Auto-mirror paused"
        }
    }

    func setICloudMirrorEnabled(_ enabled: Bool) {
        iCloudMirrorEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.iCloudMirrorEnabledKey)
        if enabled {
            syncSessionsToICloudDrive(userInitiated: true)
        } else {
            iCloudMirrorStatusText = "Auto-mirror paused"
        }
    }

    func syncSessionsToICloudDrive(userInitiated: Bool = false) {
        iCloudMirrorAvailable = iCloudMirror.isICloudDriveAvailable
        guard iCloudMirrorEnabled || userInitiated else {
            iCloudMirrorStatusText = "Auto-mirror paused"
            return
        }
        do {
            let summary = try iCloudMirror.mirrorAllSessions(from: sessionsDirectory)
            iCloudMirrorAvailable = true
            let noun = summary.totalActiveCount == 1 ? "brief" : "briefs"
            if summary.totalActiveCount == 0 {
                iCloudMirrorStatusText = "Ready — no active briefs yet"
            } else if summary.writtenCount > 0 {
                iCloudMirrorStatusText = "Synced \(summary.totalActiveCount) \(noun) (\(summary.writtenCount) updated)"
            } else {
                iCloudMirrorStatusText = "Synced \(summary.totalActiveCount) \(noun) · up to date"
            }
            if !summary.errors.isEmpty {
                iCloudMirrorStatusText += " (\(summary.errors.count) skipped)"
            }
            if userInitiated {
                statusLine = "Mirrored \(summary.totalActiveCount) \(noun) to iCloud Drive/CharlesPro/Sessions."
                errorBanner = nil
            }
        } catch let mirrorError as ICloudMirrorError {
            iCloudMirrorAvailable = false
            iCloudMirrorStatusText = "iCloud Drive unavailable"
            if userInitiated {
                errorBanner = mirrorError.localizedDescription
            }
        } catch {
            iCloudMirrorStatusText = "Sync issue: \(error.localizedDescription)"
            if userInitiated {
                errorBanner = "iCloud Drive mirror failed: \(error.localizedDescription)"
            }
        }
    }

    func revealICloudMirrorFolder() {
        iCloudMirrorAvailable = iCloudMirror.isICloudDriveAvailable
        guard iCloudMirrorAvailable else {
            errorBanner = ICloudMirrorError.iCloudDriveUnavailable(iCloudMirror.mirrorDirectory.deletingLastPathComponent().deletingLastPathComponent()).localizedDescription
            return
        }
        do {
            try FileManager.default.createDirectory(at: iCloudMirror.mirrorDirectory, withIntermediateDirectories: true)
            NSWorkspace.shared.open(iCloudMirror.mirrorDirectory)
        } catch {
            errorBanner = "Could not open iCloud Drive folder: \(error.localizedDescription)"
        }
    }

    func rebuildSubjectOutlines() {
        let inputs: [OutlineBriefInput] = records.map { rec in
            let verifiedQuotes = rec.verification.citationResults
                .filter(\.verified)
                .map { cite in
                    OutlineVerifiedQuote(
                        recordId: rec.recordId,
                        caseTitle: rec.sourceTitle,
                        quote: cite.quote,
                        page: cite.claimedPage,
                        speaker: cite.claimedSpeaker
                    )
                }
            return OutlineBriefInput(
                recordId: rec.recordId,
                createdAt: rec.createdAt,
                subjectTag: rec.courseName,
                sourceTitle: rec.sourceTitle,
                sourceSha256: rec.sourceSha256,
                engineUsed: rec.analysis.engineUsed,
                verificationPassed: rec.verification.isPassed,
                citationsVerifiedCount: rec.verification.citationsVerifiedCount,
                citationsTotalCount: rec.verification.citationsTotalCount,
                issue: rec.analysis.irac["issue"] ?? "",
                rule: rec.analysis.irac["rule"] ?? "",
                application: rec.analysis.irac["application"] ?? "",
                conclusion: rec.analysis.irac["conclusion"] ?? "",
                controllingPrinciples: rec.teachingSession.controllingPrinciples,
                verifiedQuotes: verifiedQuotes,
                uncertainties: rec.analysis.uncertainties,
                studentNotes: rec.studentNotes
            )
        }
        let rebuilt = LivingSubjectOutlineEngine.buildOutlines(from: inputs)
        self.subjectOutlines = rebuilt
        if let currentId = selectedOutlineSubjectId, rebuilt.contains(where: { $0.id == currentId }) {
            self.selectedOutlineSubjectId = currentId
        } else if let active = selectedRecord {
            let activeKey = LivingSubjectOutlineEngine.normalizedSubjectKey(active.courseName)
            self.selectedOutlineSubjectId = rebuilt.first(where: { $0.id == activeKey })?.id ?? rebuilt.first?.id
        } else {
            self.selectedOutlineSubjectId = rebuilt.first?.id
        }

        if iCloudMirrorEnabled && iCloudMirror.isICloudDriveAvailable {
            let cloudRoot = iCloudMirror.mirrorDirectory
                .deletingLastPathComponent()
                .deletingLastPathComponent()
            _ = try? LivingSubjectOutlineEngine.mirrorOutlines(rebuilt, cloudDocsRoot: cloudRoot)
        }
    }

    func copySelectedOutline() {
        guard let outline = selectedOutline else { return }
        let text = LivingSubjectOutlineEngine.formatForWordProcessor(outline)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        statusLine = "Copied \(outline.subjectName) outline — ready to paste into Pages."
    }

    func exportSelectedOutline() {
        guard let outline = selectedOutline else { return }
        let panel = NSSavePanel()
        panel.title = "Save Living Subject Outline"
        panel.message = "Save the synthesized \(outline.subjectName) outline as Markdown."
        panel.nameFieldStringValue = LivingSubjectOutlineEngine.outlineFilename(subjectName: outline.subjectName)
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]

        let defaultDocs = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Documents/CharlesPro_Outlines", isDirectory: true)
        try? FileManager.default.createDirectory(at: defaultDocs, withIntermediateDirectories: true)
        panel.directoryURL = defaultDocs

        if panel.runModal() == .OK, let dest = panel.url {
            let markdown = LivingSubjectOutlineEngine.formatMarkdown(outline)
            do {
                try markdown.write(to: dest, atomically: true, encoding: .utf8)
                statusLine = "Saved outline to \(dest.lastPathComponent)"
                errorBanner = nil
            } catch {
                errorBanner = "Could not save outline: \(error.localizedDescription)"
            }
        }
    }

    private static func locateRepoRoot() -> URL {
        let fm = FileManager.default
        let candidates: [URL] = [
            URL(fileURLWithPath: fm.currentDirectoryPath),
            URL(fileURLWithPath: fm.currentDirectoryPath).deletingLastPathComponent(),
            URL(fileURLWithPath: "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro")
        ]
        for dir in candidates {
            let cliFile = dir.appendingPathComponent("charles_pro/cli.py")
            if fm.fileExists(atPath: cliFile.path) {
                return dir
            }
        }
        return URL(fileURLWithPath: "/Users/cj/Downloads/ParaLLMDuo_Charles_Autosave_Candidate_2026-11-18 (1)/CharlesPro")
    }

    var sessionsDirectory: URL {
        repoRoot.appendingPathComponent("saved_sessions", isDirectory: true)
    }

    func selectRecord(_ recordId: String) {
        failedRun = nil
        errorBanner = nil
        selectedRecordId = recordId
    }

    func refreshSavedSessions() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: sessionsDirectory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }

        let decoder = JSONDecoder()
        var loaded: [DeferredLearningRecord] = []
        var decodeErrors: [String] = []

        for file in files where file.pathExtension.lowercased() == "json" {
            do {
                let data = try Data(contentsOf: file)
                let rec = try decoder.decode(DeferredLearningRecord.self, from: data)
                loaded.append(rec)
            } catch {
                decodeErrors.append("\(file.lastPathComponent): \(error.localizedDescription)")
            }
        }

        loaded.sort { $0.createdAt > $1.createdAt }
        self.records = loaded
        if failedRun == nil && (selectedRecordId == nil || !loaded.contains(where: { $0.recordId == selectedRecordId })) {
            self.selectedRecordId = loaded.first?.recordId
        }
        if loaded.isEmpty && !decodeErrors.isEmpty {
            self.errorBanner = "Could not load saved sessions: \(decodeErrors.first ?? "")"
        }
        rebuildSubjectOutlines()
        if iCloudMirrorEnabled {
            syncSessionsToICloudDrive(userInitiated: false)
        }
    }

    func chooseSourceFile() {
        let panel = NSOpenPanel()
        panel.title = "Choose Case Opinion or Academic Reading"
        panel.message = "Select a PDF, Markdown, or plain text file for Charles Pro to analyze locally."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.pdf, .plainText, UTType(filenameExtension: "md") ?? .plainText]

        if panel.runModal() == .OK, let url = panel.url {
            selectedSourceURL = url
            errorBanner = nil
        }
    }

    func runAnalysis() {
        guard let sourceURL = selectedSourceURL else {
            errorBanner = "Select a PDF, Markdown, or text opinion first."
            return
        }
        let decision = analysisPolicyDecision
        if !decision.isAllowed {
            errorBanner = decision.blockedMessage
            statusLine = "Blocked by Strict No AI policy."
            return
        }

        errorBanner = nil
        failedRun = nil
        isRunning = true
        let fileName = sourceURL.lastPathComponent
        statusLine = "Running \(engineOption.shortLabel) on \(fileName)..."

        let repo = repoRoot
        let chosenEngine = engineOption
        let chosenCourse = courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "1L Study" : courseName
        let chosenPolicy = policyMode.rawValue
        let startPage = Int(startPageText.trimmingCharacters(in: .whitespaces))
        let endPage = Int(endPageText.trimmingCharacters(in: .whitespaces))
        let pythonExec = chosenEngine == .offline ? "/usr/bin/python3" : labPythonPath
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            var args = [
                "-m", "charles_pro.cli",
                "--source", sourceURL.path,
                "--course", chosenCourse,
                "--policy", chosenPolicy,
                "--engine", chosenEngine.engineArg,
                "--json"
            ]
            if let tier = chosenEngine.tierArg {
                args.append(contentsOf: ["--tier", tier])
            }
            if let sp = startPage, sp > 0 {
                args.append(contentsOf: ["--start-page", String(sp)])
            }
            if let ep = endPage, ep > 0 {
                args.append(contentsOf: ["--end-page", String(ep)])
            }

            let result = Self.executeCLI(
                pythonPath: pythonExec,
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 || result.exitCode == 1 {
                    self.failedRun = nil
                    self.refreshSavedSessions()
                    if let data = result.stdout.data(using: .utf8),
                       let summary = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let recId = summary["record_id"] as? String {
                        self.selectedRecordId = recId
                    }
                    self.activeStage = .doStage
                    self.statusLine = result.exitCode == 0
                        ? "Completed — deterministic verification passed."
                        : "Completed — unverified claims flagged in DO tab."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    let displayMsg = msg.isEmpty ? "Analysis failed (exit \(result.exitCode))." : msg
                    // Prevent cross-case confusion: never leave a prior case displayed as this run's output.
                    self.selectedRecordId = nil
                    self.failedRun = FailedRunNotice(
                        sourceFileName: fileName,
                        courseName: chosenCourse,
                        engineLabel: chosenEngine.label,
                        errorMessage: displayMsg,
                        timestamp: Date()
                    )
                    self.activeStage = .doStage
                    self.statusLine = "Failed on \(fileName) — prior sessions untouched."
                }
            }
        }
    }

    func sendDirectAsk() {
        let promptText = directPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !promptText.isEmpty else { return }

        let decision = directAskPolicyDecision
        if !decision.isAllowed {
            errorBanner = decision.blockedMessage
            statusLine = "Blocked by Strict No AI policy."
            return
        }

        directMessages.append(
            DirectDeskMessage(isUser: true, text: promptText, engineLabel: nil, timestamp: Date())
        )
        directPrompt = ""
        errorBanner = nil
        isRunning = true
        statusLine = "Charles (\(engineOption.shortLabel)) is responding..."

        let repo = repoRoot
        let chosenEngine = engineOption
        let chosenPolicy = decision.effectivePolicy.rawValue
        let pythonExec = chosenEngine == .offline ? "/usr/bin/python3" : labPythonPath
        let hfCache = labHFCachePath
        let contextRecId = includeActiveCaseContext ? selectedRecordId : nil

        Task.detached(priority: .userInitiated) {
            var args = [
                "-m", "charles_pro.cli",
                "--ask", promptText,
                "--policy", chosenPolicy,
                "--engine", chosenEngine.engineArg
            ]
            if let tier = chosenEngine.tierArg {
                args.append(contentsOf: ["--tier", tier])
            }
            if let recId = contextRecId {
                args.append(contentsOf: ["--context-record", recId])
            }

            let result = Self.executeCLI(
                pythonPath: pythonExec,
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0,
                   let data = result.stdout.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let reply = obj["response"] as? String {
                    let eng = obj["engine"] as? String ?? chosenEngine.shortLabel
                    self.directMessages.append(
                        DirectDeskMessage(isUser: false, text: reply, engineLabel: eng, timestamp: Date())
                    )
                    self.statusLine = "Ready — offline-first local mode"
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Direct task failed (exit \(result.exitCode))." : msg
                    self.statusLine = "Stopped — see notice above."
                }
            }
        }
    }

    func submitSocraticAnswer(for question: SocraticQuestionDTO) {
        guard let record = selectedRecord else { return }
        let decision = socraticPolicyDecision(for: record)
        if !decision.isAllowed {
            errorBanner = decision.blockedMessage
            statusLine = "Blocked by Strict No AI policy."
            return
        }
        let answer = draftAnswers[question.questionId] ?? ""
        isRunning = true
        statusLine = "Evaluating Socratic response..."
        errorBanner = nil

        let repo = repoRoot
        let recId = record.recordId
        let qId = question.questionId
        let hfCache = labHFCachePath

        Task.detached(priority: .userInitiated) {
            let args = [
                "-m", "charles_pro.cli",
                "--socratic-record", recId,
                "--question-id", qId,
                "--answer", answer
            ]
            let result = Self.executeCLI(
                pythonPath: "/usr/bin/python3",
                arguments: args,
                workingDirectory: repo,
                hfCachePath: hfCache
            )

            await MainActor.run {
                self.isRunning = false
                if result.exitCode == 0 {
                    self.refreshSavedSessions()
                    self.selectedRecordId = recId
                    self.statusLine = "Socratic turn saved to Deferred Learning record."
                } else {
                    let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.errorBanner = msg.isEmpty ? "Could not evaluate response." : msg
                    self.statusLine = "Evaluation failed."
                }
            }
        }
    }

    private nonisolated static func executeCLI(
        pythonPath: String,
        arguments: [String],
        workingDirectory: URL,
        hfCachePath: String
    ) -> (exitCode: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        process.arguments = arguments
        process.currentDirectoryURL = workingDirectory

        var env = ProcessInfo.processInfo.environment
        env["HF_HOME"] = hfCachePath
        env["HF_HUB_OFFLINE"] = "1"
        env["TRANSFORMERS_OFFLINE"] = "1"
        env["PYTHONUNBUFFERED"] = "1"
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        do {
            try process.run()
            let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (
                process.terminationStatus,
                String(data: outData, encoding: .utf8) ?? "",
                String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return (-1, "", "Could not launch \(pythonPath): \(error.localizedDescription)")
        }
    }
}
