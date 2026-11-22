import CharlesProMacCore
import Foundation
import Testing

@Suite("Living Subject Outlines")
struct LivingSubjectOutlineTests {
    private func makeBrief(
        id: String,
        createdAt: String,
        subject: String,
        title: String,
        verified: Bool = true,
        rule: String = "Duty is bounded by foreseeable plaintiffs.",
        conclusion: String = "No duty owed to an unforeseeable plaintiff.",
        principles: [String] = ["Risk reasonably to be perceived defines the duty to be obeyed."],
        quotes: [OutlineVerifiedQuote] = [],
        uncertainties: [String] = [],
        notes: String? = nil
    ) -> OutlineBriefInput {
        OutlineBriefInput(
            recordId: id,
            createdAt: createdAt,
            subjectTag: subject,
            sourceTitle: title,
            sourceSha256: "abcdef1234567890",
            engineUsed: "mlx-local:30b-a3b",
            verificationPassed: verified,
            citationsVerifiedCount: verified ? 2 : 1,
            citationsTotalCount: 2,
            issue: "Whether defendant owed a duty of care.",
            rule: rule,
            application: "Applied to the record facts.",
            conclusion: conclusion,
            controllingPrinciples: principles,
            verifiedQuotes: quotes,
            uncertainties: uncertainties,
            studentNotes: notes
        )
    }

    @Test("Groups briefs by normalized Subject tag and deduplicates controlling principles with attribution")
    func groupsByNormalizedSubjectAndDeduplicatesPrinciples() {
        let b1 = makeBrief(
            id: "palsgraf_1",
            createdAt: "2026-11-21T10:00:00Z",
            subject: "torts",
            title: "Palsgraf v. Long Island R.R..pdf",
            verified: true,
            principles: [
                "Risk reasonably to be perceived defines the duty to be obeyed.",
                "Negligence in the air will not do."
            ],
            notes: "Cardozo majority = duty; Andrews dissent = proximate cause."
        )
        let b2 = makeBrief(
            id: "vaughan_2",
            createdAt: "2026-11-22T05:00:00Z",
            subject: "  Torts ",
            title: "Vaughan v. Menlove.pdf",
            verified: false,
            rule: "Objective reasonable person standard governs breach.",
            conclusion: "Defendant liable despite acting to the best of his own judgment.",
            principles: [
                "risk reasonably to be perceived defines the duty to be obeyed.",
                "Breach is measured objectively, not by subjective good faith."
            ],
            uncertainties: ["Confirm jury instruction wording on p. 4."]
        )
        let b3 = makeBrief(
            id: "brown_1",
            createdAt: "2026-11-20T09:00:00Z",
            subject: "Con Law",
            title: "Brown v. Board of Education.pdf",
            verified: true,
            rule: "Separate educational facilities are inherently unequal under the Equal Protection Clause.",
            conclusion: "Plessy doctrine rejected in public education.",
            principles: ["State-mandated school segregation violates the Fourteenth Amendment."]
        )

        let outlines = LivingSubjectOutlineEngine.buildOutlines(from: [b1, b2, b3])
        #expect(outlines.count == 2)

        // Most recently updated subject ("Torts") comes first, using newest capitalization
        let torts = outlines[0]
        #expect(torts.subjectName == "Torts")
        #expect(torts.caseCount == 2)
        #expect(torts.verifiedCaseCount == 1)
        #expect(torts.needsCheckCaseCount == 1)
        #expect(torts.ruleEntries.count == 2)

        // Shared principle should appear once with both cases attributed
        #expect(torts.controllingPrinciples.count == 3)
        let shared = torts.controllingPrinciples.first {
            $0.text.lowercased().contains("risk reasonably to be perceived")
        }
        #expect(shared?.sourceCaseTitles.count == 2)

        // Student notes & open reading checks preserved
        #expect(torts.studentTakeaways.count == 1)
        #expect(torts.openQuestions.count == 2) // 1 unverified check + 1 record uncertainty

        let conLaw = outlines[1]
        #expect(conLaw.subjectName == "Con Law")
        #expect(conLaw.caseCount == 1)
    }

    @Test("Falls back cleanly to General Study for blank subject tags")
    func blankSubjectFallsBackToGeneralStudy() {
        let brief = makeBrief(
            id: "misc_1",
            createdAt: "2026-11-22T05:00:00Z",
            subject: "   ",
            title: "Sample_Case.md"
        )
        let outlines = LivingSubjectOutlineEngine.buildOutlines(from: [brief])
        #expect(outlines.count == 1)
        #expect(outlines[0].subjectName == "General Study")
        #expect(outlines[0].ruleEntries[0].caseTitle == "Sample_Case")
    }

    @Test("Formats Markdown and Pages output and mirrors outlines cleanly to iCloud Drive")
    func formatsAndMirrorsOutlinesToICloudDrive() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProOutlineTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        let quote = OutlineVerifiedQuote(
            recordId: "palsgraf_1",
            caseTitle: "Palsgraf",
            quote: "The orbit of the danger as disclosed to the eye of reasonable vigilance would be the orbit of the duty.",
            page: 3,
            speaker: "Cardozo, C.J."
        )
        let brief = makeBrief(
            id: "palsgraf_1",
            createdAt: "2026-11-22T05:00:00Z",
            subject: "Torts",
            title: "Palsgraf.pdf",
            quotes: [quote],
            notes: "Key 1L duty case."
        )
        let outlines = LivingSubjectOutlineEngine.buildOutlines(from: [brief])

        let md = LivingSubjectOutlineEngine.formatMarkdown(outlines[0])
        #expect(md.contains("# Torts — Living Subject Outline"))
        #expect(md.contains("Palsgraf"))
        #expect(md.contains("orbit of the danger"))
        #expect(md.contains("Key 1L duty case."))

        let pages = LivingSubjectOutlineEngine.formatForWordProcessor(outlines[0])
        #expect(pages.contains("TORTS — LIVING SUBJECT OUTLINE"))

        // First mirror writes 1 outline file
        let firstWritten = try LivingSubjectOutlineEngine.mirrorOutlines(outlines, cloudDocsRoot: root)
        #expect(firstWritten == 1)

        // Second mirror with no changes writes 0
        let secondWritten = try LivingSubjectOutlineEngine.mirrorOutlines(outlines, cloudDocsRoot: root)
        #expect(secondWritten == 0)

        // Clearing briefs removes stale outline file cleanly
        _ = try LivingSubjectOutlineEngine.mirrorOutlines([], cloudDocsRoot: root)
        let outlinesDir = root.appendingPathComponent(LivingSubjectOutlineEngine.iCloudOutlinesSubpath, isDirectory: true)
        let remaining = try FileManager.default.contentsOfDirectory(at: outlinesDir, includingPropertiesForKeys: nil)
        #expect(remaining.isEmpty)
    }
}
