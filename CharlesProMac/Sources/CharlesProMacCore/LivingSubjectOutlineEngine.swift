import Foundation

// MARK: - Living Subject Outlines (Strictly Offline & Source-Grounded)
// Synthesizes rules, holdings, controlling principles, verified verbatim quotes,
// open reading checks, and student interpretations across saved briefs grouped by Subject tag.

public struct OutlineVerifiedQuote: Equatable, Sendable, Identifiable {
    public var id: String { "\(recordId)-\(page)-\(quote.prefix(24))" }
    public let recordId: String
    public let caseTitle: String
    public let quote: String
    public let page: Int
    public let speaker: String

    public init(
        recordId: String,
        caseTitle: String,
        quote: String,
        page: Int,
        speaker: String
    ) {
        self.recordId = recordId
        self.caseTitle = caseTitle
        self.quote = quote
        self.page = page
        self.speaker = speaker
    }
}

public struct OutlineBriefInput: Equatable, Sendable {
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
    public let verifiedQuotes: [OutlineVerifiedQuote]
    public let uncertainties: [String]
    public let studentNotes: String?

    public init(
        recordId: String,
        createdAt: String,
        subjectTag: String,
        sourceTitle: String,
        sourceSha256: String,
        engineUsed: String,
        verificationPassed: Bool,
        citationsVerifiedCount: Int,
        citationsTotalCount: Int,
        issue: String,
        rule: String,
        application: String,
        conclusion: String,
        controllingPrinciples: [String],
        verifiedQuotes: [OutlineVerifiedQuote],
        uncertainties: [String],
        studentNotes: String?
    ) {
        self.recordId = recordId
        self.createdAt = createdAt
        self.subjectTag = subjectTag
        self.sourceTitle = sourceTitle
        self.sourceSha256 = sourceSha256
        self.engineUsed = engineUsed
        self.verificationPassed = verificationPassed
        self.citationsVerifiedCount = citationsVerifiedCount
        self.citationsTotalCount = citationsTotalCount
        self.issue = issue
        self.rule = rule
        self.application = application
        self.conclusion = conclusion
        self.controllingPrinciples = controllingPrinciples
        self.verifiedQuotes = verifiedQuotes
        self.uncertainties = uncertainties
        self.studentNotes = studentNotes
    }
}

public struct OutlineRuleEntry: Equatable, Sendable, Identifiable {
    public var id: String { recordId }
    public let recordId: String
    public let caseTitle: String
    public let createdAt: String
    public let sourceSha256Prefix: String
    public let verificationPassed: Bool
    public let citationsVerifiedCount: Int
    public let citationsTotalCount: Int
    public let issue: String
    public let rule: String
    public let holding: String

    public init(
        recordId: String,
        caseTitle: String,
        createdAt: String,
        sourceSha256Prefix: String,
        verificationPassed: Bool,
        citationsVerifiedCount: Int,
        citationsTotalCount: Int,
        issue: String,
        rule: String,
        holding: String
    ) {
        self.recordId = recordId
        self.caseTitle = caseTitle
        self.createdAt = createdAt
        self.sourceSha256Prefix = sourceSha256Prefix
        self.verificationPassed = verificationPassed
        self.citationsVerifiedCount = citationsVerifiedCount
        self.citationsTotalCount = citationsTotalCount
        self.issue = issue
        self.rule = rule
        self.holding = holding
    }
}

public struct OutlineAttributedItem: Equatable, Sendable, Identifiable {
    public var id: String { "\(sourceCaseTitles.joined(separator: "|"))-\(text.prefix(40))" }
    public let text: String
    public let sourceCaseTitles: [String]
    public let recordIds: [String]

    public init(text: String, sourceCaseTitles: [String], recordIds: [String]) {
        self.text = text
        self.sourceCaseTitles = sourceCaseTitles
        self.recordIds = recordIds
    }
}

public struct LivingSubjectOutline: Equatable, Sendable, Identifiable {
    public let id: String
    public let subjectName: String
    public let caseCount: Int
    public let verifiedCaseCount: Int
    public let needsCheckCaseCount: Int
    public let latestUpdatedAt: String
    public let ruleEntries: [OutlineRuleEntry]
    public let controllingPrinciples: [OutlineAttributedItem]
    public let verifiedQuotes: [OutlineVerifiedQuote]
    public let studentTakeaways: [OutlineAttributedItem]
    public let openQuestions: [OutlineAttributedItem]

    public init(
        id: String,
        subjectName: String,
        caseCount: Int,
        verifiedCaseCount: Int,
        needsCheckCaseCount: Int,
        latestUpdatedAt: String,
        ruleEntries: [OutlineRuleEntry],
        controllingPrinciples: [OutlineAttributedItem],
        verifiedQuotes: [OutlineVerifiedQuote],
        studentTakeaways: [OutlineAttributedItem],
        openQuestions: [OutlineAttributedItem]
    ) {
        self.id = id
        self.subjectName = subjectName
        self.caseCount = caseCount
        self.verifiedCaseCount = verifiedCaseCount
        self.needsCheckCaseCount = needsCheckCaseCount
        self.latestUpdatedAt = latestUpdatedAt
        self.ruleEntries = ruleEntries
        self.controllingPrinciples = controllingPrinciples
        self.verifiedQuotes = verifiedQuotes
        self.studentTakeaways = studentTakeaways
        self.openQuestions = openQuestions
    }
}

public enum LivingSubjectOutlineEngine {
    public static let defaultSubjectName = "General Study"
    public static let iCloudOutlinesSubpath = "CharlesPro/Outlines"

    /// Normalizes a subject tag for grouping (case-insensitive, collapsed whitespace).
    public static func normalizedSubjectKey(_ raw: String) -> String {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        if trimmed.isEmpty {
            return defaultSubjectName.lowercased()
        }
        return trimmed.lowercased()
    }

    /// Returns a clean display name for a subject tag.
    public static func displaySubjectName(_ raw: String) -> String {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return trimmed.isEmpty ? defaultSubjectName : trimmed
    }

    /// Synthesizes Living Subject Outlines across all supplied briefs, grouped by Subject tag.
    /// Outlines are sorted by most recently updated subject first, then alphabetically.
    public static func buildOutlines(from briefs: [OutlineBriefInput]) -> [LivingSubjectOutline] {
        guard !briefs.isEmpty else { return [] }

        var grouped: [String: [OutlineBriefInput]] = [:]
        var preferredDisplayNames: [String: String] = [:]

        // Sort newest-first so the most recent capitalization of a subject tag wins naturally.
        let sortedBriefs = briefs.sorted { lhs, rhs in
            if lhs.createdAt != rhs.createdAt {
                return lhs.createdAt > rhs.createdAt
            }
            return lhs.recordId > rhs.recordId
        }

        for brief in sortedBriefs {
            let key = normalizedSubjectKey(brief.subjectTag)
            grouped[key, default: []].append(brief)
            if preferredDisplayNames[key] == nil {
                preferredDisplayNames[key] = displaySubjectName(brief.subjectTag)
            }
        }

        var outlines: [LivingSubjectOutline] = []
        for (key, groupBriefs) in grouped {
            let subjectName = preferredDisplayNames[key] ?? defaultSubjectName
            let outline = synthesizeSingleOutline(id: key, subjectName: subjectName, briefs: groupBriefs)
            outlines.append(outline)
        }

        outlines.sort { lhs, rhs in
            if lhs.latestUpdatedAt != rhs.latestUpdatedAt {
                return lhs.latestUpdatedAt > rhs.latestUpdatedAt
            }
            return lhs.subjectName.localizedCaseInsensitiveCompare(rhs.subjectName) == .orderedAscending
        }
        return outlines
    }

    private static func synthesizeSingleOutline(
        id: String,
        subjectName: String,
        briefs: [OutlineBriefInput]
    ) -> LivingSubjectOutline {
        let verifiedCount = briefs.filter(\.verificationPassed).count
        let needsCheckCount = briefs.count - verifiedCount
        let latestUpdatedAt = briefs.map(\.createdAt).max() ?? ""

        let ruleEntries: [OutlineRuleEntry] = briefs.map { brief in
            OutlineRuleEntry(
                recordId: brief.recordId,
                caseTitle: cleanCaseTitle(brief.sourceTitle),
                createdAt: brief.createdAt,
                sourceSha256Prefix: String(brief.sourceSha256.prefix(12)),
                verificationPassed: brief.verificationPassed,
                citationsVerifiedCount: brief.citationsVerifiedCount,
                citationsTotalCount: brief.citationsTotalCount,
                issue: brief.issue.trimmingCharacters(in: .whitespacesAndNewlines),
                rule: brief.rule.trimmingCharacters(in: .whitespacesAndNewlines),
                holding: brief.conclusion.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }

        // Deduplicate controlling principles (case-insensitive) while preserving all supporting case attributions.
        var principleOrder: [String] = []
        var principleMap: [String: (text: String, titles: [String], ids: [String])] = [:]
        for brief in briefs {
            let title = cleanCaseTitle(brief.sourceTitle)
            for rawPrinciple in brief.controllingPrinciples {
                let cleaned = rawPrinciple.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { continue }
                let dedupeKey = cleaned.lowercased()
                if var existing = principleMap[dedupeKey] {
                    if !existing.ids.contains(brief.recordId) {
                        existing.titles.append(title)
                        existing.ids.append(brief.recordId)
                        principleMap[dedupeKey] = existing
                    }
                } else {
                    principleOrder.append(dedupeKey)
                    principleMap[dedupeKey] = (cleaned, [title], [brief.recordId])
                }
            }
        }
        let principles: [OutlineAttributedItem] = principleOrder.compactMap { key in
            guard let item = principleMap[key] else { return nil }
            return OutlineAttributedItem(
                text: item.text,
                sourceCaseTitles: item.titles,
                recordIds: item.ids
            )
        }

        // Aggregate verified verbatim quotes across the subject's briefs.
        let verifiedQuotes: [OutlineVerifiedQuote] = briefs.flatMap(\.verifiedQuotes)

        // Aggregate student's own saved interpretations & notes.
        let studentTakeaways: [OutlineAttributedItem] = briefs.compactMap { brief in
            guard let notes = brief.studentNotes?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !notes.isEmpty else {
                return nil
            }
            return OutlineAttributedItem(
                text: notes,
                sourceCaseTitles: [cleanCaseTitle(brief.sourceTitle)],
                recordIds: [brief.recordId]
            )
        }

        // Aggregate open record uncertainties and unverified direct-reading flags.
        var openQuestions: [OutlineAttributedItem] = []
        for brief in briefs {
            let title = cleanCaseTitle(brief.sourceTitle)
            if !brief.verificationPassed {
                openQuestions.append(
                    OutlineAttributedItem(
                        text: "Direct Reading Check pending (\(brief.citationsVerifiedCount)/\(brief.citationsTotalCount) quotes auto-matched) — verify flagged passages in PDF.",
                        sourceCaseTitles: [title],
                        recordIds: [brief.recordId]
                    )
                )
            }
            for rawUnc in brief.uncertainties {
                let cleaned = rawUnc.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { continue }
                openQuestions.append(
                    OutlineAttributedItem(
                        text: cleaned,
                        sourceCaseTitles: [title],
                        recordIds: [brief.recordId]
                    )
                )
            }
        }

        return LivingSubjectOutline(
            id: id,
            subjectName: subjectName,
            caseCount: briefs.count,
            verifiedCaseCount: verifiedCount,
            needsCheckCaseCount: needsCheckCount,
            latestUpdatedAt: latestUpdatedAt,
            ruleEntries: ruleEntries,
            controllingPrinciples: principles,
            verifiedQuotes: verifiedQuotes,
            studentTakeaways: studentTakeaways,
            openQuestions: openQuestions
        )
    }

    // MARK: - Export Formatters (Markdown & Clean Word Processor / Pages)

    public static func formatMarkdown(_ outline: LivingSubjectOutline) -> String {
        var lines: [String] = []
        lines.append("# \(outline.subjectName) — Living Subject Outline")
        lines.append("")
        lines.append("- **Cases Synthesized:** \(outline.caseCount) (\(outline.verifiedCaseCount) source-verified, \(outline.needsCheckCaseCount) direct-reading check)")
        if !outline.latestUpdatedAt.isEmpty {
            lines.append("- **Latest Brief Timestamp:** `\(outline.latestUpdatedAt)`")
        }
        lines.append("")

        lines.append("## Synthesized Rules & Holdings")
        lines.append("")
        for entry in outline.ruleEntries {
            let badge = entry.verificationPassed ? "VERIFIED" : "CHECK PDF"
            lines.append("### \(entry.caseTitle) [`\(badge)` · `\(entry.sourceSha256Prefix)`]")
            if !entry.issue.isEmpty {
                lines.append("- **Issue:** \(entry.issue)")
            }
            if !entry.rule.isEmpty {
                lines.append("- **Rule:** \(entry.rule)")
            }
            if !entry.holding.isEmpty {
                lines.append("- **Holding / Conclusion:** \(entry.holding)")
            }
            lines.append("")
        }

        if !outline.controllingPrinciples.isEmpty {
            lines.append("## Controlling Principles Across Cases")
            lines.append("")
            for item in outline.controllingPrinciples {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("- \(item.text) *(\(sources))*")
            }
            lines.append("")
        }

        if !outline.studentTakeaways.isEmpty {
            lines.append("## Your Interpretations & Notes")
            lines.append("")
            for item in outline.studentTakeaways {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("- **\(sources):** \(item.text)")
            }
            lines.append("")
        }

        if !outline.verifiedQuotes.isEmpty {
            lines.append("## Verified Verbatim Authorities")
            lines.append("")
            for q in outline.verifiedQuotes {
                lines.append("- **\(q.caseTitle)** (p. \(q.page), \(q.speaker)): \"\(q.quote)\"")
            }
            lines.append("")
        }

        if !outline.openQuestions.isEmpty {
            lines.append("## Direct Reading Checks & Open Questions")
            lines.append("")
            for item in outline.openQuestions {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("- **\(sources):** \(item.text)")
            }
            lines.append("")
        }

        return lines.joined(separator: "\n")
    }

    public static func formatForWordProcessor(_ outline: LivingSubjectOutline) -> String {
        var lines: [String] = []
        lines.append("\(outline.subjectName.uppercased()) — LIVING SUBJECT OUTLINE")
        lines.append("Cases Synthesized: \(outline.caseCount) (\(outline.verifiedCaseCount) verified, \(outline.needsCheckCaseCount) check PDF)")
        lines.append("")

        lines.append("SYNTHESIZED RULES & HOLDINGS")
        for entry in outline.ruleEntries {
            let status = entry.verificationPassed ? "VERIFIED" : "CHECK PDF"
            lines.append("\(entry.caseTitle) [\(status)]")
            if !entry.issue.isEmpty { lines.append("  Issue: \(entry.issue)") }
            if !entry.rule.isEmpty { lines.append("  Rule: \(entry.rule)") }
            if !entry.holding.isEmpty { lines.append("  Holding: \(entry.holding)") }
            lines.append("")
        }

        if !outline.controllingPrinciples.isEmpty {
            lines.append("CONTROLLING PRINCIPLES ACROSS CASES")
            for item in outline.controllingPrinciples {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("• \(item.text.replacingOccurrences(of: "*", with: "")) (\(sources))")
            }
            lines.append("")
        }

        if !outline.studentTakeaways.isEmpty {
            lines.append("YOUR INTERPRETATIONS & NOTES")
            for item in outline.studentTakeaways {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("• \(sources): \(item.text)")
            }
            lines.append("")
        }

        if !outline.verifiedQuotes.isEmpty {
            lines.append("VERIFIED QUOTES & PAGE ANCHORS")
            for q in outline.verifiedQuotes {
                lines.append("• \(q.caseTitle) (p. \(q.page), \(q.speaker)): \"\(q.quote)\"")
            }
            lines.append("")
        }

        if !outline.openQuestions.isEmpty {
            lines.append("DIRECT READING CHECKS & OPEN QUESTIONS")
            for item in outline.openQuestions {
                let sources = item.sourceCaseTitles.joined(separator: "; ")
                lines.append("• \(sources): \(item.text)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Optional iCloud Drive Markdown Mirroring (`iCloud Drive/CharlesPro/Outlines`)

    public static func outlineFilename(subjectName: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\?*\"<>|\n\r\t")
        let replaced = subjectName.unicodeScalars.map { scalar -> Character in
            if forbidden.contains(scalar) || CharacterSet.whitespaces.contains(scalar) {
                return "_"
            }
            return Character(scalar)
        }
        let clean = String(replaced)
            .replacingOccurrences(of: "_+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_. "))
        return "\(clean.isEmpty ? "General_Study" : clean)_Outline.md"
    }

    /// Mirrors generated Living Subject Outlines as Markdown files into `cloudDocsRoot/CharlesPro/Outlines`.
    /// Removes stale outline `.md` files for subjects that no longer have active briefs, and skips unchanged bytes.
    @discardableResult
    public static func mirrorOutlines(
        _ outlines: [LivingSubjectOutline],
        cloudDocsRoot: URL,
        fileManager: FileManager = .default
    ) throws -> Int {
        var isDir: ObjCBool = false
        guard fileManager.fileExists(atPath: cloudDocsRoot.path, isDirectory: &isDir), isDir.boolValue else {
            throw ICloudMirrorError.iCloudDriveUnavailable(cloudDocsRoot)
        }

        let outlinesDir = cloudDocsRoot.appendingPathComponent(iCloudOutlinesSubpath, isDirectory: true)
        try fileManager.createDirectory(at: outlinesDir, withIntermediateDirectories: true)

        var activeFilenames = Set<String>()
        var writtenCount = 0

        for outline in outlines {
            let filename = outlineFilename(subjectName: outline.subjectName)
            activeFilenames.insert(filename)
            let dest = outlinesDir.appendingPathComponent(filename)
            let data = Data(formatMarkdown(outline).utf8)
            if fileManager.fileExists(atPath: dest.path),
               let existing = try? Data(contentsOf: dest),
               existing == data {
                continue
            }
            try data.write(to: dest, options: .atomic)
            writtenCount += 1
        }

        // Remove stale outline files when all briefs for a subject have been archived.
        if let existingFiles = try? fileManager.contentsOfDirectory(
            at: outlinesDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) {
            for file in existingFiles
                where file.lastPathComponent.hasSuffix("_Outline.md")
                && !activeFilenames.contains(file.lastPathComponent) {
                try? fileManager.removeItem(at: file)
            }
        }

        return writtenCount
    }

    private static func cleanCaseTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = trimmed.lowercased()
        for ext in [".pdf", ".txt", ".md", ".markdown"] {
            if lowered.hasSuffix(ext) {
                return String(trimmed.dropLast(ext.count))
            }
        }
        return trimmed
    }
}
