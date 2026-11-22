import CharlesProMacCore
import SwiftUI

// MARK: - DO Stage: Grounded IRAC, Verification Gate, 3-Column Evidence Split & NEEDS_REVIEW

struct DoStageView: View {
    @ObservedObject var store: CharlesProStore
    let record: DeferredLearningRecord

    private let iracOrder: [(key: String, title: String)] = [
        ("facts", "Facts"),
        ("issue", "Issue"),
        ("rule", "Rule"),
        ("application", "Application"),
        ("conclusion", "Conclusion")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            readingCheckBanner
            studentInterpretationCard
            escalationBannerIfNeeded
            iracSection
            evidenceTriadSection
        }
    }

    private var readingCheckBanner: some View {
        let ver = record.verification
        let tint: Color = ver.isPassed ? ScholarPalette.verified : ScholarPalette.warning
        let unverifiedCites = ver.citationResults.filter { !$0.verified }
        let failedChecks = ver.checks.filter { !$0.passed }

        return ScholarCard(accentBorder: tint) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    ScholarPill(
                        text: ver.isPassed ? "SOURCE CHECK PASSED" : "DIRECT READING CHECK",
                        tint: tint,
                        monospaced: true
                    )
                    ScholarPill(
                        text: "\(ver.citationsVerifiedCount)/\(ver.citationsTotalCount) QUOTES AUTO-MATCHED",
                        tint: ver.citationsVerifiedCount == ver.citationsTotalCount && ver.citationsTotalCount > 0
                            ? ScholarPalette.verified
                            : ScholarPalette.brass,
                        monospaced: true
                    )
                    Spacer()
                    Text("SHA-256 \(record.sourceSha256.prefix(12))")
                        .font(ScholarType.mono)
                        .foregroundStyle(ScholarPalette.inkMuted)
                }

                if !ver.isPassed {
                    Text("Before relying on this brief, read the flagged passage(s) directly in your PDF and jot down your own interpretation below:")
                        .font(ScholarType.body)
                        .foregroundStyle(ScholarPalette.inkPrimary)

                    if !unverifiedCites.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(unverifiedCites) { cite in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("p. \(cite.claimedPage)")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(ScholarPalette.brass)
                                    Text("Read \(cite.claimedSpeaker) directly to confirm: “\(cite.quote)”")
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(ScholarPalette.inkSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }

                    if !failedChecks.isEmpty {
                        DisclosureGroup(isExpanded: $store.showTechnicalDetails) {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(failedChecks) { check in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(check.check)
                                            .font(ScholarType.monoBold)
                                            .foregroundStyle(ScholarPalette.warning)
                                        ForEach(check.findings, id: \.self) { finding in
                                            Text("• \(finding)")
                                                .font(ScholarType.mono)
                                                .foregroundStyle(ScholarPalette.inkMuted)
                                                .textSelection(.enabled)
                                        }
                                    }
                                }
                            }
                            .padding(.top, 6)
                        } label: {
                            Text("Technical verification details")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                        }
                        .tint(ScholarPalette.brass)
                    }
                }
            }
        }
    }

    private var studentInterpretationCard: some View {
        let binding = Binding<String>(
            get: { store.draftNotes[record.recordId] ?? record.studentNotes ?? "" },
            set: { store.draftNotes[record.recordId] = $0 }
        )

        return ScholarCard(accentBorder: ScholarPalette.brass.opacity(0.75)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        ScholarEyebrow(text: "Your Own Legal Reading")
                        Text("Your Interpretation & Notes")
                            .font(ScholarType.cardHeading)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                    }
                    Spacer()
                    if let saved = record.studentNotes, !saved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ScholarPill(text: "SAVED", tint: ScholarPalette.verified, monospaced: true)
                    }
                }

                Text("Write your own takeaway after checking the opinion directly—even a rough first read builds stronger recall and legal judgment than passive summaries.")
                    .font(ScholarType.caption)
                    .foregroundStyle(ScholarPalette.inkSecondary)

                TextEditor(text: binding)
                    .font(ScholarType.body)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 74)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(ScholarPalette.canvasDeep.opacity(0.55))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                            )
                    )

                HStack {
                    Spacer()
                    Button {
                        store.saveStudentNote(for: record.recordId)
                    } label: {
                        Text(store.isRunning ? "Saving..." : "Save My Interpretation")
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isRunning)
                }
            }
        }
    }

    @ViewBuilder
    private var escalationBannerIfNeeded: some View {
        if let esc = record.verification.escalationRecommendation, esc.recommended == true {
            ScholarCard(accentBorder: ScholarPalette.warning) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        ScholarEyebrow(text: "Proofread Escalation Recommended")
                        Spacer()
                        if let target = esc.targetEngine {
                            ScholarPill(text: target, tint: ScholarPalette.warning, monospaced: true)
                        }
                    }
                    if let message = esc.message {
                        Text(message)
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                    }
                }
            }
        }
    }

    private var iracSection: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        ScholarEyebrow(text: "Structured Case Brief")
                        Text("IRAC Analysis")
                            .font(ScholarType.sectionTitle)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                    }
                    Spacer()
                    ScholarPill(text: record.analysis.engineUsed, tint: ScholarPalette.brass, monospaced: true)
                }

                ForEach(iracOrder, id: \.key) { item in
                    if let text = record.analysis.irac[item.key], !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.title.uppercased())
                                .font(ScholarType.eyebrow)
                                .tracking(1.0)
                                .foregroundStyle(ScholarPalette.brass)
                            Text(text)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        .padding(.top, 2)
                    }
                }
            }
        }
    }

    private var evidenceTriadSection: some View {
        HStack(alignment: .top, spacing: 14) {
            evidenceColumn(
                eyebrow: "Verified Facts",
                items: record.analysis.verifiedFacts,
                tint: ScholarPalette.verified
            )
            evidenceColumn(
                eyebrow: "Legal Inferences",
                items: record.analysis.inferences,
                tint: ScholarPalette.brass
            )
            evidenceColumn(
                eyebrow: "Record Uncertainties",
                items: record.analysis.uncertainties,
                tint: ScholarPalette.warning
            )
        }
    }

    private func evidenceColumn(eyebrow: String, items: [String], tint: Color) -> some View {
        ScholarCard(accentBorder: tint.opacity(0.65), padding: 15) {
            VStack(alignment: .leading, spacing: 10) {
                Text(eyebrow.uppercased())
                    .font(ScholarType.eyebrow)
                    .tracking(1.0)
                    .foregroundStyle(tint)
                if items.isEmpty {
                    Text("None recorded.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.inkMuted)
                } else {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, line in
                        Text("• \(line)")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}

// MARK: - TEACH Stage: Doctrine, Controlling Principles & Citation Audit

struct TeachStageView: View {
    let record: DeferredLearningRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !record.verification.isPassed {
                UnverifiedStudyMaterialWarning(record: record)
            }
            ScholarCard {
                VStack(alignment: .leading, spacing: 12) {
                    ScholarEyebrow(text: "Charles Teach Briefing")
                    Text("Doctrinal Overview")
                        .font(ScholarType.sectionTitle)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                    Text(record.teachingSession.overview)
                        .font(ScholarType.body)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .lineSpacing(4)
                        .textSelection(.enabled)

                    if !record.teachingSession.controllingPrinciples.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("CONTROLLING PRINCIPLES")
                                .font(ScholarType.eyebrow)
                                .tracking(1.0)
                                .foregroundStyle(ScholarPalette.brass)
                                .padding(.top, 6)

                            ForEach(Array(record.teachingSession.controllingPrinciples.enumerated()), id: \.offset) { idx, principle in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(idx + 1).")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(ScholarPalette.brass)
                                    Text(principle)
                                        .font(ScholarType.body)
                                        .foregroundStyle(ScholarPalette.inkSecondary)
                                        .lineSpacing(3)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
            }

            ScholarCard {
                VStack(alignment: .leading, spacing: 12) {
                    ScholarEyebrow(text: "Source Grounding Audit")
                    Text("Verbatim Citation Checks")
                        .font(ScholarType.sectionTitle)
                        .foregroundStyle(ScholarPalette.inkPrimary)

                    if record.verification.citationResults.isEmpty {
                        Text("No verbatim quotes were extracted for this session.")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkMuted)
                    } else {
                        ForEach(record.verification.citationResults) { cite in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 8) {
                                    ScholarPill(
                                        text: cite.verified ? "VERIFIED" : "UNVERIFIED",
                                        tint: cite.verified ? ScholarPalette.verified : ScholarPalette.danger,
                                        monospaced: true
                                    )
                                    Text("p. \(cite.claimedPage) · \(cite.claimedSection) · \(cite.claimedSpeaker)")
                                        .font(ScholarType.mono)
                                        .foregroundStyle(ScholarPalette.inkMuted)
                                    Spacer()
                                }
                                Text("“\(cite.quote)”")
                                    .font(ScholarType.body)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                    .italic()
                                    .textSelection(.enabled)
                                if !cite.verified, let reason = cite.reason, !reason.isEmpty {
                                    Text(reason)
                                        .font(ScholarType.mono)
                                        .foregroundStyle(ScholarPalette.danger)
                                }
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(ScholarPalette.canvasDeep.opacity(0.45))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                                    )
                            )
                        }
                    }
                }
            }
        }
    }
}

// MARK: - CHALLENGE Stage: Interactive Socratic Cold-Call Drill

struct ChallengeStageView: View {
    @ObservedObject var store: CharlesProStore
    let record: DeferredLearningRecord

    var body: some View {
        let policyDecision = store.socraticPolicyDecision(for: record)
        VStack(alignment: .leading, spacing: 18) {
            if let blocked = policyDecision.blockedMessage {
                ScholarCard(accentBorder: ScholarPalette.danger) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(ScholarPalette.danger)
                        VStack(alignment: .leading, spacing: 4) {
                            ScholarEyebrow(text: "Academic Integrity Lockout")
                            Text(blocked)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                        }
                    }
                }
            }
            if !record.verification.isPassed {
                UnverifiedStudyMaterialWarning(record: record)
            }
            ScholarCard {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        ScholarEyebrow(text: "Retrieval Practice & Cold-Call Prep")
                        Text("Socratic Challenge")
                            .font(ScholarType.sectionTitle)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                        Text("Attempt each question before reading Charles's model guidance. Responses are saved to your Deferred Learning record.")
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                    }
                    Spacer()
                    ScholarPill(
                        text: record.reviewCompleted ? "REVIEW COMPLETE" : "IN PROGRESS",
                        tint: record.reviewCompleted ? ScholarPalette.verified : ScholarPalette.brass,
                        monospaced: true
                    )
                }
            }

            ForEach(record.teachingSession.socraticQuestions) { question in
                questionCard(question)
            }
        }
    }

    private func questionCard(_ question: SocraticQuestionDTO) -> some View {
        let latestAttempt = record.socraticHistory.last(where: { $0.questionId == question.questionId })
        let binding = Binding<String>(
            get: { store.draftAnswers[question.questionId] ?? latestAttempt?.studentAnswer ?? "" },
            set: { store.draftAnswers[question.questionId] = $0 }
        )

        return ScholarCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ScholarPill(text: question.stage, tint: ScholarPalette.brass, monospaced: true)
                    Text("Anchor: p. \(question.anchorPage) (\(question.anchorSection))")
                        .font(ScholarType.mono)
                        .foregroundStyle(ScholarPalette.inkMuted)
                    Spacer()
                    if let attempt = latestAttempt {
                        let verdictTint: Color = attempt.evaluation.verdict == "SOLID_FOUNDATION"
                            ? ScholarPalette.verified
                            : ScholarPalette.warning
                        ScholarPill(text: attempt.evaluation.verdict, tint: verdictTint, monospaced: true)
                    }
                }

                Text(question.prompt)
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                    .lineSpacing(3)
                    .textSelection(.enabled)

                TextEditor(text: binding)
                    .font(ScholarType.body)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 84)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(ScholarPalette.canvasDeep.opacity(0.55))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                            )
                    )

                HStack {
                    Spacer()
                    Button {
                        store.submitSocraticAnswer(for: question)
                    } label: {
                        Text(store.isRunning ? "Evaluating..." : "Submit Cold-Call Attempt")
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isRunning)
                }

                if let attempt = latestAttempt {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("CHARLES FEEDBACK")
                            .font(ScholarType.eyebrow)
                            .tracking(1.0)
                            .foregroundStyle(ScholarPalette.brass)
                        Text(attempt.evaluation.feedback)
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .lineSpacing(3)
                        Text("Guidance: \(attempt.evaluation.modelGuidance)")
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                            .lineSpacing(3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(ScholarPalette.brassSoft)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(ScholarPalette.brass.opacity(0.32), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }
}

// MARK: - ASK CHARLES Stage: Direct Task & Study Desk (Outside Formal IRAC Intake)

struct AskCharlesStageView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        let policyDecision = store.directAskPolicyDecision
        VStack(alignment: .leading, spacing: 18) {
            if let blocked = policyDecision.blockedMessage {
                ScholarCard(accentBorder: ScholarPalette.danger) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(ScholarPalette.danger)
                        VStack(alignment: .leading, spacing: 4) {
                            ScholarEyebrow(text: "Academic Integrity Lockout")
                            Text(blocked)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                        }
                    }
                }
            }
            ScholarCard {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            ScholarEyebrow(text: "Direct Task & Legal Study Desk")
                            Text("Ask Charles Directly")
                                .font(ScholarType.sectionTitle)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                        }
                        Spacer()
                        ScholarPill(text: store.engineOption.shortLabel, tint: ScholarPalette.brass, monospaced: true)
                    }
                    Text("Ask Charles to outline a rule, compare doctrines, draft study notes, or answer a follow-up question directly—outside the formal IRAC pipeline.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.inkSecondary)

                    if let active = store.selectedRecord {
                        Toggle(isOn: $store.includeActiveCaseContext) {
                            Text("Ground answer in active case: \(active.sourceTitle)")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .toggleStyle(.switch)
                        .tint(ScholarPalette.brass)
                        .padding(.top, 2)
                    }
                }
            }

            if store.directMessages.isEmpty {
                ScholarCard(padding: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        ScholarEyebrow(text: "Examples")
                        Text("• \"Turn the Rule 37(e) spoliation test from Warner into a 4-point exam attack checklist.\"")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                        Text("• \"Explain why collateral estoppel didn't bind BI from the BII MDL order in plain English.\"")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                        Text("• \"How does EU AI Act risk tiering compare to US sectoral privacy enforcement?\"")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                    }
                }
            } else {
                ForEach(store.directMessages) { msg in
                    ScholarCard(accentBorder: msg.isUser ? nil : ScholarPalette.brass) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ScholarEyebrow(text: msg.isUser ? "You" : "Charles Pro")
                                Spacer()
                                if let eng = msg.engineLabel {
                                    Text(eng)
                                        .font(ScholarType.mono)
                                        .foregroundStyle(ScholarPalette.inkMuted)
                                }
                            }
                            Text(msg.text)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                    }
                }
            }

            ScholarCard {
                VStack(alignment: .leading, spacing: 12) {
                    TextEditor(text: $store.directPrompt)
                        .font(ScholarType.body)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 88)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ScholarPalette.canvasDeep.opacity(0.55))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                                )
                        )

                    HStack {
                        Text(store.statusLine)
                            .font(ScholarType.caption)
                            .foregroundStyle(ScholarPalette.inkMuted)
                        Spacer()
                        Button {
                            store.sendDirectAsk()
                        } label: {
                            HStack(spacing: 6) {
                                if store.isRunning {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(store.isRunning ? "Thinking Locally..." : "Send to Charles")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isRunning || store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}

// MARK: - Empty Study Desk State

struct EmptyStudyStateView: View {
    let onChooseFile: () -> Void
    let onAskDirectly: () -> Void

    var body: some View {
        ScholarCard(padding: 32) {
            VStack(alignment: .leading, spacing: 14) {
                ScholarEyebrow(text: "Charles Pro · Law Student Research Desk")
                Text("Select a judicial opinion or ask Charles directly.")
                    .font(ScholarType.displayTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                Text("Charles Pro runs offline on your MacBook Pro with Do → Teach → Challenge, fail-closed verbatim citation verification, and direct study tasking.")
                    .font(ScholarType.body)
                    .foregroundStyle(ScholarPalette.inkSecondary)
                    .lineSpacing(4)
                HStack(spacing: 12) {
                    Button(action: onChooseFile) {
                        Text("Choose Opinion or PDF")
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)

                    Button(action: onAskDirectly) {
                        Text("Ask Charles Directly")
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(ScholarPalette.inkSecondary)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .scholarGlassInteractive(tint: nil, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: 560, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(40)
    }
}
