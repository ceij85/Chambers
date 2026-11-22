import CharlesProMacCore
import SwiftUI

// MARK: - OUTLINES Stage: Living Subject Outlines (Auto-Refreshed Across Saved Briefs)

struct OutlinesStageView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if store.subjectOutlines.isEmpty {
                emptyOutlinesCard
            } else {
                subjectSelectorBar
                if let outline = store.selectedOutline {
                    outlineHeaderCard(outline)
                    synthesizedRulesCard(outline)
                    if !outline.controllingPrinciples.isEmpty {
                        attributedListCard(
                            eyebrow: "Doctrinal Synthesis",
                            title: "Controlling Principles Across Cases",
                            items: outline.controllingPrinciples,
                            accent: ScholarPalette.brass
                        )
                    }
                    if !outline.studentTakeaways.isEmpty {
                        attributedListCard(
                            eyebrow: "Your Own Legal Reading",
                            title: "Your Interpretations & Synthesis Notes",
                            items: outline.studentTakeaways,
                            accent: ScholarPalette.verified
                        )
                    }
                    if !outline.verifiedQuotes.isEmpty {
                        verifiedQuotesCard(outline)
                    }
                    if !outline.openQuestions.isEmpty {
                        attributedListCard(
                            eyebrow: "Direct Reading Checks",
                            title: "Open Questions & Passages to Verify",
                            items: outline.openQuestions,
                            accent: ScholarPalette.warning
                        )
                    }
                }
            }
        }
    }

    private var emptyOutlinesCard: some View {
        ScholarCard(padding: 24) {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Living Subject Outlines")
                Text("No Subject Outlines Yet")
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                Text("Tag briefs in Case Intake (e.g., Torts, Con Law, Civ Pro, AI Law). As you save briefs, Charles Pro automatically synthesizes rules, holdings, controlling principles, and your notes into a living outline for each subject.")
                    .font(ScholarType.body)
                    .foregroundStyle(ScholarPalette.inkSecondary)
                    .lineSpacing(4)
            }
        }
    }

    private var subjectSelectorBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(store.subjectOutlines) { outline in
                    let isSelected = outline.id == store.selectedOutline?.id
                    Button {
                        store.selectedOutlineSubjectId = outline.id
                    } label: {
                        HStack(spacing: 7) {
                            Text(outline.subjectName)
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(isSelected ? ScholarPalette.brass : ScholarPalette.inkPrimary)
                            Text("\(outline.caseCount)")
                                .font(ScholarType.monoBold)
                                .foregroundStyle(isSelected ? ScholarPalette.inkPrimary : ScholarPalette.inkMuted)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .contentShape(Capsule())
                        .scholarGlassInteractive(
                            tint: isSelected ? ScholarPalette.brass : nil,
                            cornerRadius: 999
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func outlineHeaderCard(_ outline: LivingSubjectOutline) -> some View {
        ScholarCard(accentBorder: ScholarPalette.brass.opacity(0.65)) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    ScholarEyebrow(text: "Living Subject Outline · Auto-Refreshed")
                    Text(outline.subjectName)
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                    HStack(spacing: 8) {
                        ScholarPill(
                            text: "\(outline.caseCount) \(outline.caseCount == 1 ? "CASE" : "CASES")",
                            tint: ScholarPalette.brass,
                            monospaced: true
                        )
                        ScholarPill(
                            text: "\(outline.verifiedCaseCount) VERIFIED",
                            tint: ScholarPalette.verified,
                            monospaced: true
                        )
                        if outline.needsCheckCaseCount > 0 {
                            ScholarPill(
                                text: "\(outline.needsCheckCaseCount) CHECK PDF",
                                tint: ScholarPalette.warning,
                                monospaced: true
                            )
                        }
                    }
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        store.copySelectedOutline()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.doc")
                            Text("Copy for Pages")
                        }
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                        .scholarGlassInteractive(tint: nil, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.exportSelectedOutline()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                            Text("Save Outline (.md)")
                        }
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Capsule())
                        .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func synthesizedRulesCard(_ outline: LivingSubjectOutline) -> some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 14) {
                ScholarEyebrow(text: "Source-Grounded Rule Synthesis")
                Text("Rules & Holdings by Case")
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)

                ForEach(outline.ruleEntries) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text(entry.caseTitle)
                                .font(ScholarType.cardHeading)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                            ScholarPill(
                                text: entry.verificationPassed ? "VERIFIED" : "CHECK PDF",
                                tint: entry.verificationPassed ? ScholarPalette.verified : ScholarPalette.warning,
                                monospaced: true
                            )
                            Text("SHA \(entry.sourceSha256Prefix)")
                                .font(ScholarType.mono)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            Spacer()
                            Button {
                                store.selectRecord(entry.recordId)
                                store.activeStage = .doStage
                            } label: {
                                Text("Open Brief")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ScholarPalette.brass)
                            }
                            .buttonStyle(.plain)
                        }

                        if !entry.issue.isEmpty {
                            labeledLine(label: "ISSUE", text: entry.issue)
                        }
                        if !entry.rule.isEmpty {
                            labeledLine(label: "RULE", text: entry.rule)
                        }
                        if !entry.holding.isEmpty {
                            labeledLine(label: "HOLDING", text: entry.holding)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(ScholarPalette.canvasDeep.opacity(0.45))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                            )
                    )
                }
            }
        }
    }

    private func labeledLine(label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(ScholarType.eyebrow)
                .tracking(0.9)
                .foregroundStyle(ScholarPalette.brass)
            Text(text)
                .font(ScholarType.body)
                .foregroundStyle(ScholarPalette.inkSecondary)
                .lineSpacing(3)
                .textSelection(.enabled)
        }
    }

    private func attributedListCard(
        eyebrow: String,
        title: String,
        items: [OutlineAttributedItem],
        accent: Color
    ) -> some View {
        ScholarCard(accentBorder: accent.opacity(0.55)) {
            VStack(alignment: .leading, spacing: 12) {
                ScholarEyebrow(text: eyebrow)
                Text(title)
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)

                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("• \(item.text)")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                        Text("Source: \(item.sourceCaseTitles.joined(separator: " · "))")
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                    }
                }
            }
        }
    }

    private func verifiedQuotesCard(_ outline: LivingSubjectOutline) -> some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 12) {
                ScholarEyebrow(text: "Exam Citation Bank")
                Text("Verified Verbatim Authorities")
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)

                ForEach(outline.verifiedQuotes) { quote in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 8) {
                            ScholarPill(text: "VERIFIED", tint: ScholarPalette.verified, monospaced: true)
                            Text("\(quote.caseTitle) · p. \(quote.page) · \(quote.speaker)")
                                .font(ScholarType.mono)
                                .foregroundStyle(ScholarPalette.inkMuted)
                        }
                        Text("“\(quote.quote)”")
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .italic()
                            .textSelection(.enabled)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
