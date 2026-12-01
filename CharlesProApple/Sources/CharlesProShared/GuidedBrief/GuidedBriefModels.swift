import CryptoKit
import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

// MARK: - Guided Case Briefing — Sidecar Data Models + Sterling Bridge Results
// Architectural Invariant: Imported court-opinion PDFs are strictly read-only.
// All student writing, pinned SourceAnchors, Sterling verified chunks, self-checks,
// and PencilKit strokes live in Chambers' sidecar JSON store.

public enum GuidedBriefStep: String, CaseIterable, Codable, Sendable, Identifiable {
    case proceduralPosture
    case facts
    case issue
    case rule
    case application
    case conclusion
    case holding
    case dissent

    public var id: String { rawValue }

    public var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    public var title: String {
        switch self {
        case .proceduralPosture: return "Procedural Posture"
        case .facts: return "Facts"
        case .issue: return "Issue"
        case .rule: return "Rule"
        case .application: return "Application"
        case .conclusion: return "Conclusion"
        case .holding: return "Holding"
        case .dissent: return "Concurrence / Dissent"
        }
    }

    public var shortLabel: String {
        switch self {
        case .proceduralPosture: return "Posture"
        case .facts: return "Facts"
        case .issue: return "Issue"
        case .rule: return "Rule"
        case .application: return "Apply"
        case .conclusion: return "Concl."
        case .holding: return "Holding"
        case .dissent: return "Dissent"
        }
    }

    public var isOptionalForCompletion: Bool {
        self == .dissent
    }

    public var guidingPrompt: String {
        switch self {
        case .proceduralPosture:
            return "Who sued whom, what happened in the lower court(s), and how did this case reach this court?"
        case .facts:
            return "Which specific, legally relevant facts triggered the dispute? Leave out background details that do not affect the outcome."
        case .issue:
            return "Frame the precise legal question the court must answer (Whether [party] [legal standard] when [key facts])."
        case .rule:
            return "State the governing legal rule, test, or statutory standard the court applies. Pin the exact passage from the opinion."
        case .application:
            return "How does the court apply the rule to these specific facts? Note which facts carried the most weight."
        case .conclusion:
            return "What is the court's final disposition (affirmed, reversed, remanded, dismissed) and immediate result?"
        case .holding:
            return "Write a concise 1–2 sentence takeaway linking the rule to the key facts so you can recall it on an exam."
        case .dissent:
            return "If there is a concurring or dissenting opinion, where does it split from the majority? Leave blank for unanimous decisions."
        }
    }
}

public enum SourceSpeakerRole: String, CaseIterable, Codable, Sendable, Identifiable {
    case majority = "Majority"
    case dissent = "Dissent"
    case concurrence = "Concurrence"
    case reporterHeadnote = "Reporter / Headnote"
    case quotedAuthority = "Quoted Authority"
    case footnote = "Footnote"

    public var id: String { rawValue }
}

/// Codable representation of a rectangle in PDF page coordinate space
/// (origin at bottom-left, Y increasing upward).
public struct PDFRectBox: Codable, Equatable, Hashable, Sendable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(cgRect: CGRect) {
        self.x = Double(cgRect.origin.x)
        self.y = Double(cgRect.origin.y)
        self.width = Double(cgRect.size.width)
        self.height = Double(cgRect.size.height)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

/// Page-pinned verbatim quotation attached to a brief step for deterministic Source Verification.
public struct SourceAnchor: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let step: GuidedBriefStep
    public let quotedText: String
    /// Zero-based PDF page index (display as `pageIndex + 1`).
    public let pageIndex: Int
    /// Optional printed reporter page number (e.g., 162 N.E. 100) if student enters one.
    public var printedPageLabel: String?
    public var speakerRole: SourceSpeakerRole
    /// Tight per-line PDF bounds from `PDFSelection.selectionsByLine()`.
    public let lineRects: [PDFRectBox]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        step: GuidedBriefStep,
        quotedText: String,
        pageIndex: Int,
        printedPageLabel: String? = nil,
        speakerRole: SourceSpeakerRole = .majority,
        lineRects: [PDFRectBox],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.step = step
        self.quotedText = quotedText
        self.pageIndex = max(0, pageIndex)
        self.printedPageLabel = printedPageLabel
        self.speakerRole = speakerRole
        self.lineRects = lineRects
        self.createdAt = createdAt
    }

    public var displayPageNumber: Int { pageIndex + 1 }

    public var citationChipLabel: String {
        if let printed = printedPageLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !printed.isEmpty {
            return "\(printed) (PDF p. \(displayPageNumber))"
        }
        return "p. \(displayPageNumber)"
    }
}

public struct GuidedStepEntry: Codable, Equatable, Sendable {
    public var text: String
    /// Serialized `PKDrawing.dataRepresentation()` stored outside the PDF file.
    public var pencilDrawingData: Data?
    public var updatedAt: Date

    public init(text: String = "", pencilDrawingData: Data? = nil, updatedAt: Date = Date()) {
        self.text = text
        self.pencilDrawingData = pencilDrawingData
        self.updatedAt = updatedAt
    }

    public var hasContent: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (pencilDrawingData?.isEmpty == false)
    }
}

/// Deterministic, non-AI structured self-check item for the Challenge room.
public struct GuidedSelfCheckItem: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let category: String
    public let prompt: String
    public let linkedStep: GuidedBriefStep
    public var studentResponse: String
    public var confidenceRating: Int // 0 = unrated, 1...5
    public var isChecked: Bool

    public init(
        id: String,
        category: String,
        prompt: String,
        linkedStep: GuidedBriefStep,
        studentResponse: String = "",
        confidenceRating: Int = 0,
        isChecked: Bool = false
    ) {
        self.id = id
        self.category = category
        self.prompt = prompt
        self.linkedStep = linkedStep
        self.studentResponse = studentResponse
        self.confidenceRating = min(max(confidenceRating, 0), 5)
        self.isChecked = isChecked
    }
}

/// Immutable metadata for a locally copied, read-only judicial opinion PDF.
public struct CaseDocumentMetadata: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var title: String
    public var subjectTag: String
    public let storedPDFFileName: String
    public let originalFileName: String
    public let sourceSha256: String
    public let pageCount: Int
    public let hasSelectableTextLayer: Bool
    public let importedAt: Date
    public var citation: String?
    public var courtName: String?
    public var decisionDate: String?
    public var sourceURL: String?
    public var sourceOrigin: String?

    public init(
        id: UUID = UUID(),
        title: String,
        subjectTag: String = "",
        storedPDFFileName: String,
        originalFileName: String,
        sourceSha256: String,
        pageCount: Int,
        hasSelectableTextLayer: Bool,
        importedAt: Date = Date(),
        citation: String? = nil,
        courtName: String? = nil,
        decisionDate: String? = nil,
        sourceURL: String? = nil,
        sourceOrigin: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subjectTag = subjectTag
        self.storedPDFFileName = storedPDFFileName
        self.originalFileName = originalFileName
        self.sourceSha256 = sourceSha256
        self.pageCount = max(0, pageCount)
        self.hasSelectableTextLayer = hasSelectableTextLayer
        self.importedAt = importedAt
        self.citation = citation
        self.courtName = courtName
        self.decisionDate = decisionDate
        self.sourceURL = sourceURL
        self.sourceOrigin = sourceOrigin
    }
}

/// Complete student-authored guided brief record stored as sidecar JSON.
/// Build 4: Includes `policyMode` and optional `sterlingBreakdown` for on-the-fly verified chunk breakdowns.
public struct GuidedCaseBrief: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID { document.id }
    public var document: CaseDocumentMetadata
    public var policyMode: String
    public var activeStep: GuidedBriefStep
    public var entries: [GuidedBriefStep: GuidedStepEntry]
    public var anchors: [SourceAnchor]
    public var teachExplanation: String
    public var selfChecks: [GuidedSelfCheckItem]
    public var organicSocraticQuestions: [OrganicSocraticQuestion]?
    public var sterlingBreakdown: SterlingBreakdownResult?
    public var updatedAt: Date

    public var resolvedPolicyMode: CoursePolicyMode {
        CoursePolicyMode.parse(policyMode, fallback: .studyOnly)
    }

    public init(
        document: CaseDocumentMetadata,
        policyMode: String = CoursePolicyMode.studyOnly.rawValue,
        activeStep: GuidedBriefStep = .proceduralPosture,
        entries: [GuidedBriefStep: GuidedStepEntry] = [:],
        anchors: [SourceAnchor] = [],
        teachExplanation: String = "",
        selfChecks: [GuidedSelfCheckItem]? = nil,
        organicSocraticQuestions: [OrganicSocraticQuestion]? = nil,
        sterlingBreakdown: SterlingBreakdownResult? = nil,
        updatedAt: Date = Date()
    ) {
        self.document = document
        self.policyMode = policyMode
        self.activeStep = activeStep
        self.entries = entries
        self.anchors = anchors
        self.teachExplanation = teachExplanation
        self.selfChecks = selfChecks ?? Self.defaultSelfChecks()
        self.organicSocraticQuestions = organicSocraticQuestions
        self.sterlingBreakdown = sterlingBreakdown
        self.updatedAt = updatedAt
    }

    public enum CodingKeys: String, CodingKey {
        case document
        case policyMode
        case activeStep
        case entries
        case anchors
        case teachExplanation
        case selfChecks
        case organicSocraticQuestions
        case sterlingBreakdown
        case updatedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        document = try c.decode(CaseDocumentMetadata.self, forKey: .document)
        policyMode = try c.decodeIfPresent(String.self, forKey: .policyMode) ?? CoursePolicyMode.studyOnly.rawValue
        activeStep = try c.decodeIfPresent(GuidedBriefStep.self, forKey: .activeStep) ?? .proceduralPosture
        entries = try c.decodeIfPresent([GuidedBriefStep: GuidedStepEntry].self, forKey: .entries) ?? [:]
        anchors = try c.decodeIfPresent([SourceAnchor].self, forKey: .anchors) ?? []
        teachExplanation = try c.decodeIfPresent(String.self, forKey: .teachExplanation) ?? ""
        selfChecks = try c.decodeIfPresent([GuidedSelfCheckItem].self, forKey: .selfChecks) ?? Self.defaultSelfChecks()
        organicSocraticQuestions = try c.decodeIfPresent([OrganicSocraticQuestion].self, forKey: .organicSocraticQuestions)
        sterlingBreakdown = try c.decodeIfPresent(SterlingBreakdownResult.self, forKey: .sterlingBreakdown)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    public func text(for step: GuidedBriefStep) -> String {
        entries[step]?.text ?? ""
    }

    public mutating func setText(_ value: String, for step: GuidedBriefStep, now: Date = Date()) {
        var entry = entries[step] ?? GuidedStepEntry()
        entry.text = value
        entry.updatedAt = now
        entries[step] = entry
        updatedAt = now
    }

    public mutating func setPencilDrawingData(_ data: Data?, for step: GuidedBriefStep, now: Date = Date()) {
        var entry = entries[step] ?? GuidedStepEntry()
        entry.pencilDrawingData = data
        entry.updatedAt = now
        entries[step] = entry
        updatedAt = now
    }

    public func anchors(for step: GuidedBriefStep) -> [SourceAnchor] {
        anchors.filter { $0.step == step }
    }

    public mutating func addAnchor(_ anchor: SourceAnchor, now: Date = Date()) {
        anchors.append(anchor)
        updatedAt = now
    }

    public mutating func removeAnchor(id: UUID, now: Date = Date()) {
        anchors.removeAll { $0.id == id }
        updatedAt = now
    }

    public var completedRequiredStepCount: Int {
        GuidedBriefStep.allCases
            .filter { !$0.isOptionalForCompletion }
            .filter { entries[$0]?.hasContent == true }
            .count
    }

    public var totalRequiredStepCount: Int {
        GuidedBriefStep.allCases.filter { !$0.isOptionalForCompletion }.count
    }

    public var isCoreBriefComplete: Bool {
        completedRequiredStepCount == totalRequiredStepCount
    }

    public static func defaultSelfChecks() -> [GuidedSelfCheckItem] {
        [
            GuidedSelfCheckItem(
                id: "sc-facts-to-rule",
                category: "Element Alignment",
                prompt: "Do the specific facts you wrote satisfy (or fail) every element of your stated Rule? Identify any missing link.",
                linkedStep: .application
            ),
            GuidedSelfCheckItem(
                id: "sc-holding-precision",
                category: "Holding Scope",
                prompt: "Is your Holding narrow enough to reflect what the court actually decided—without overstating dicta or reporter headnotes as binding law?",
                linkedStep: .holding
            ),
            GuidedSelfCheckItem(
                id: "sc-fact-flip",
                category: "Counter-Fact Stress Test",
                prompt: "What single change to the material facts would likely flip the court's outcome under this Rule?",
                linkedStep: .facts
            ),
            GuidedSelfCheckItem(
                id: "sc-source-grounding",
                category: "Source Verification",
                prompt: "Have you pinned at least one exact quotation from the opinion supporting your Rule or Holding—and confirmed the speaker (Majority vs. Dissent vs. Quoted Authority)?",
                linkedStep: .rule
            ),
            GuidedSelfCheckItem(
                id: "sc-posture-check",
                category: "Procedural Framing",
                prompt: "Did the standard of review or procedural posture (e.g., motion to dismiss, summary judgment, appeal) shape what the court assumed as true?",
                linkedStep: .proceduralPosture
            )
        ]
    }
}

public struct OrganicSocraticQuestion: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public var focusArea: String
    public var prompt: String
    public var anchorPage: Int?
    public var guidanceHint: String
    public var studentAnswer: String
    public var earlGreyCritique: String?

    public init(
        id: UUID = UUID(),
        focusArea: String,
        prompt: String,
        anchorPage: Int? = nil,
        guidanceHint: String = "",
        studentAnswer: String = "",
        earlGreyCritique: String? = nil
    ) {
        self.id = id
        self.focusArea = focusArea
        self.prompt = prompt
        self.anchorPage = anchorPage
        self.guidanceHint = guidanceHint
        self.studentAnswer = studentAnswer
        self.earlGreyCritique = earlGreyCritique
    }
}

// MARK: - Projection Into LivingSubjectOutlineEngine (`OutlineBriefInput` Compatible)

public struct GuidedOutlineQuoteProjection: Equatable, Sendable {
    public let recordId: String
    public let caseTitle: String
    public let quote: String
    public let page: Int
    public let speaker: String
}

public struct GuidedOutlineProjection: Equatable, Sendable {
    public let recordId: String
    public let createdAt: String
    public let subjectTag: String
    public let sourceTitle: String
    public let sourceSha256: String
    public let engineUsed: String
    public let verificationPassed: Bool
    public let citationsVerifiedCount: Int
    public let citationsTotalCount: Int
    public let issue: String
    public let rule: String
    public let application: String
    public let conclusion: String
    public let controllingPrinciples: [String]
    public let verifiedQuotes: [GuidedOutlineQuoteProjection]
    public let uncertainties: [String]
    public let studentNotes: String?
}

public extension GuidedCaseBrief {
    func makeOutlineProjection() -> GuidedOutlineProjection {
        let iso = ISO8601DateFormatter()
        let recordId = document.id.uuidString
        let holdingText = text(for: .holding).trimmingCharacters(in: .whitespacesAndNewlines)
        let conclusionText = text(for: .conclusion).trimmingCharacters(in: .whitespacesAndNewlines)
        let combinedConclusion: String
        if !holdingText.isEmpty && !conclusionText.isEmpty {
            combinedConclusion = "\(holdingText) (Disposition: \(conclusionText))"
        } else {
            combinedConclusion = !holdingText.isEmpty ? holdingText : conclusionText
        }

        let quotes = anchors.map { anchor in
            GuidedOutlineQuoteProjection(
                recordId: recordId,
                caseTitle: document.title,
                quote: anchor.quotedText,
                page: anchor.displayPageNumber,
                speaker: anchor.speakerRole.rawValue
            )
        }

        var openItems: [String] = []
        if !document.hasSelectableTextLayer {
            openItems.append("Imported PDF has no selectable text layer (scanned document) — verify quotes manually.")
        }
        if anchors.isEmpty {
            openItems.append("No source passages pinned yet — pin key quotes from the PDF for Source Verification.")
        }
        let dissentText = text(for: .dissent).trimmingCharacters(in: .whitespacesAndNewlines)
        let teachText = teachExplanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let notesParts = [
            teachText.isEmpty ? nil : "Own-Words Explanation: \(teachText)",
            dissentText.isEmpty ? nil : "Concurrence / Dissent: \(dissentText)"
        ].compactMap { $0 }

        return GuidedOutlineProjection(
            recordId: recordId,
            createdAt: iso.string(from: updatedAt),
            subjectTag: document.subjectTag,
            sourceTitle: document.title,
            sourceSha256: document.sourceSha256,
            engineUsed: sterlingBreakdown?.engineLabel ?? "Student-Authored (No AI)",
            verificationPassed: !anchors.isEmpty && document.hasSelectableTextLayer,
            citationsVerifiedCount: anchors.count,
            citationsTotalCount: anchors.count,
            issue: text(for: .issue),
            rule: text(for: .rule),
            application: text(for: .application),
            conclusion: combinedConclusion,
            controllingPrinciples: holdingText.isEmpty ? [] : [holdingText],
            verifiedQuotes: quotes,
            uncertainties: openItems,
            studentNotes: notesParts.isEmpty ? nil : notesParts.joined(separator: "\n\n")
        )
    }
}

// MARK: - Local Read-Only PDF Vault & Atomic Sidecar Persistence

public enum GuidedBriefStorageError: LocalizedError, Equatable {
    case unreadablePDF(String)
    case encryptedPDF(String)
    case emptyPDF(String)

    public var errorDescription: String? {
        switch self {
        case .unreadablePDF(let name):
            return "Could not open “\(name)” as a valid PDF document."
        case .encryptedPDF(let name):
            return "“\(name)” is password-protected. Unlock or export an unprotected copy first."
        case .emptyPDF(let name):
            return "“\(name)” contains zero readable pages."
        }
    }
}

public final class GuidedBriefLocalStore: Sendable {
    public let rootDirectory: URL
    public let pdfsDirectory: URL
    public let briefsDirectory: URL

    public init(rootDirectory: URL) {
        self.rootDirectory = rootDirectory
        self.pdfsDirectory = rootDirectory.appendingPathComponent("Opinions", isDirectory: true)
        self.briefsDirectory = rootDirectory.appendingPathComponent("GuidedBriefs", isDirectory: true)
    }

    public func ensureDirectoriesExist() throws {
        try FileManager.default.createDirectory(at: pdfsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: briefsDirectory, withIntermediateDirectories: true)
    }

    public func pdfURL(for brief: GuidedCaseBrief) -> URL {
        pdfsDirectory.appendingPathComponent(brief.document.storedPDFFileName)
    }

    public func briefJSONURL(for id: UUID) -> URL {
        briefsDirectory.appendingPathComponent("\(id.uuidString).json")
    }

    /// Imports ANY new opinion PDF offline via security-scoped resource access, copies raw bytes
    /// untouched into `Opinions/`, computes SHA-256, checks text layer availability, and creates
    /// a brand-new `GuidedCaseBrief` sidecar file (never rejects a new opinion for mismatched SHA-256).
    public func importPDF(
        from sourceURL: URL,
        subjectTag: String = "",
        policyMode: CoursePolicyMode = .studyOnly
    ) throws -> GuidedCaseBrief {
        let didAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let rawData = try Data(contentsOf: sourceURL)
        let rawStem = sourceURL.deletingPathExtension().lastPathComponent
        let cleanTitle = Self.prettifyCaseTitle(rawStem)
        return try importPDFData(
            rawData,
            title: cleanTitle,
            originalFileName: sourceURL.lastPathComponent,
            subjectTag: subjectTag,
            policyMode: policyMode,
            sourceOrigin: "Local PDF"
        )
    }

    /// Imports raw PDF bytes into `Opinions/`, computes SHA-256, verifies text layer,
    /// and creates a read-only `GuidedCaseBrief` with optional public-reporter provenance.
    public func importPDFData(
        _ rawData: Data,
        title: String,
        originalFileName: String,
        subjectTag: String = "",
        policyMode: CoursePolicyMode = .studyOnly,
        citation: String? = nil,
        courtName: String? = nil,
        decisionDate: String? = nil,
        sourceURL: String? = nil,
        sourceOrigin: String? = nil
    ) throws -> GuidedCaseBrief {
        try ensureDirectoriesExist()

        let sha = SHA256.hash(data: rawData).map { String(format: "%02x", $0) }.joined()

        #if canImport(PDFKit)
        guard let pdf = PDFDocument(data: rawData) else {
            throw GuidedBriefStorageError.unreadablePDF(originalFileName)
        }
        if pdf.isLocked {
            throw GuidedBriefStorageError.encryptedPDF(originalFileName)
        }
        guard pdf.pageCount > 0 else {
            throw GuidedBriefStorageError.emptyPDF(originalFileName)
        }
        let pageCount = pdf.pageCount
        var hasText = false
        for i in 0..<min(pageCount, 5) {
            if let pageText = pdf.page(at: i)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pageText.isEmpty {
                hasText = true
                break
            }
        }
        #else
        let pageCount = 1
        let hasText = true
        #endif

        let id = UUID()
        let storedFileName = "\(id.uuidString).pdf"
        let destPDF = pdfsDirectory.appendingPathComponent(storedFileName)
        try rawData.write(to: destPDF, options: .atomic)

        let resolvedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let metadata = CaseDocumentMetadata(
            id: id,
            title: resolvedTitle.isEmpty ? "Untitled Opinion" : resolvedTitle,
            subjectTag: subjectTag,
            storedPDFFileName: storedFileName,
            originalFileName: originalFileName,
            sourceSha256: sha,
            pageCount: pageCount,
            hasSelectableTextLayer: hasText,
            citation: citation,
            courtName: courtName,
            decisionDate: decisionDate,
            sourceURL: sourceURL,
            sourceOrigin: sourceOrigin
        )

        let brief = GuidedCaseBrief(document: metadata, policyMode: policyMode.rawValue)
        try save(brief)
        return brief
    }

    public static func prettifyCaseTitle(_ rawFilenameStem: String) -> String {
        let cleaned = rawFilenameStem
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Untitled Opinion" : cleaned
    }

    public func save(_ brief: GuidedCaseBrief) throws {
        try ensureDirectoriesExist()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(brief)
        try data.write(to: briefJSONURL(for: brief.id), options: .atomic)
    }

    public func loadAllBriefs() throws -> [GuidedCaseBrief] {
        try ensureDirectoriesExist()
        let urls = try FileManager.default.contentsOfDirectory(
            at: briefsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter { $0.pathExtension.lowercased() == "json" }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var loaded: [GuidedCaseBrief] = []
        for url in urls {
            if let data = try? Data(contentsOf: url),
               let brief = try? decoder.decode(GuidedCaseBrief.self, from: data) {
                loaded.append(brief)
            }
        }
        return loaded.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func delete(_ brief: GuidedCaseBrief) throws {
        let fm = FileManager.default
        let jsonURL = briefJSONURL(for: brief.id)
        let pdf = pdfURL(for: brief)
        if fm.fileExists(atPath: jsonURL.path) {
            try fm.removeItem(at: jsonURL)
        }
        if fm.fileExists(atPath: pdf.path) {
            try fm.removeItem(at: pdf)
        }
    }
}
