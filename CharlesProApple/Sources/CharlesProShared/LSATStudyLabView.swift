import Foundation
import SwiftUI

// MARK: - LSAT Study Lab (Offline 75-Question & 5-Passage Bank)
// Loads chambers_lsat_content_pack_v1.json directly from Bundle.module (100% offline,
// zero LSAC content, Road-to-165 Logical Reasoning + Reading Comprehension drills).

public struct LSATContentPack: Codable, Sendable {
    public let questions: [LSATQuestion]
    public let passages: [LSATPassage]
}

public struct LSATQuestion: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let type: String
    public let difficulty: String
    public let stem: String
    public let choices: [String]
    public let answerIndex: Int
    public let explanations: [String]
    public let stimulus: String?
    public let passageID: String?

    public var isReadingComp: Bool {
        passageID != nil
    }
}

public struct LSATPassage: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let subject: String
    public let isComparative: Bool
    public let paragraphs: [LSATParagraph]
}

public struct LSATParagraph: Codable, Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let text: String
}

public enum LSATBankLoader {
    public static func loadBundledPack() -> LSATContentPack? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "chambers_lsat_content_pack_v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(LSATContentPack.self, from: data) else {
            return nil
        }
        return pack
    }
}

public enum LSATSectionFilter: String, CaseIterable, Identifiable {
    case all = "All (75)"
    case logicalReasoning = "Logical Reasoning"
    case readingComp = "Reading Comp"
    public var id: String { rawValue }
}

public enum LSATDifficultyFilter: String, CaseIterable, Identifiable {
    case all = "All Levels"
    case foundation = "Foundation"
    case core = "Core"
    case challenge = "Challenge"
    public var id: String { rawValue }
}

@MainActor
private final class LSATStudyLabState: ObservableObject {
    @Published var pack: LSATContentPack?
    @Published var sectionFilter: LSATSectionFilter = .all
    @Published var difficultyFilter: LSATDifficultyFilter = .all
    @Published var currentIndex: Int = 0
    @Published var selectedChoices: [String: Int] = [:]
    @Published var revealedQuestions: Set<String> = []

    init() {
        self.pack = LSATBankLoader.loadBundledPack()
    }

    var filteredQuestions: [LSATQuestion] {
        guard let pack else { return [] }
        return pack.questions.filter { q in
            let matchesSection: Bool
            switch sectionFilter {
            case .all: matchesSection = true
            case .logicalReasoning: matchesSection = !q.isReadingComp
            case .readingComp: matchesSection = q.isReadingComp
            }
            let matchesDifficulty = (difficultyFilter == .all) || (q.difficulty.lowercased() == difficultyFilter.rawValue.lowercased())
            return matchesSection && matchesDifficulty
        }
    }

    var currentQuestion: LSATQuestion? {
        let list = filteredQuestions
        guard !list.isEmpty else { return nil }
        return list[min(currentIndex, list.count - 1)]
    }

    func passage(for question: LSATQuestion) -> LSATPassage? {
        guard let pid = question.passageID else { return nil }
        return pack?.passages.first(where: { $0.id == pid })
    }

    var answeredCount: Int { revealedQuestions.count }

    var correctCount: Int {
        guard let pack else { return 0 }
        return revealedQuestions.filter { qid in
            guard let q = pack.questions.first(where: { $0.id == qid }),
                  let picked = selectedChoices[qid] else { return false }
            return picked == q.answerIndex
        }.count
    }

    func selectFilterChanged() {
        currentIndex = 0
    }
}

#if os(iOS) || os(macOS)
public struct LSATStudyLabView: View {
    @StateObject private var lab = LSATStudyLabState()
    private let letters = ["A", "B", "C", "D", "E"]

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard

                if let question = lab.currentQuestion {
                    let list = lab.filteredQuestions
                    if let passage = lab.passage(for: question) {
                        passageCard(passage)
                    }
                    questionCard(question, position: min(lab.currentIndex, list.count - 1) + 1, total: list.count)
                } else {
                    ScholarCard {
                        Text("No questions match the current filter.")
                            .font(ScholarType.body)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    }
                }
            }
            .frame(maxWidth: 820, alignment: .leading)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var headerCard: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        ScholarEyebrow(text: "Road to 165 · Offline Bank")
                        Text("LSAT Study Lab")
                            .font(ScholarType.displayTitle)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }
                    Spacer()
                    if lab.answeredCount > 0 {
                        let pct = Int((Double(lab.correctCount) / Double(lab.answeredCount)) * 100.0)
                        ScholarPill(
                            text: "\(lab.correctCount)/\(lab.answeredCount) (\(pct)%)",
                            tint: ChambersEditorialTheme.verified,
                            monospaced: true
                        )
                    }
                }

                HStack(spacing: 12) {
                    Picker("Section", selection: $lab.sectionFilter) {
                        ForEach(LSATSectionFilter.allCases) { s in
                            Text(s.rawValue).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: lab.sectionFilter) { _, _ in lab.selectFilterChanged() }

                    Picker("Difficulty", selection: $lab.difficultyFilter) {
                        ForEach(LSATDifficultyFilter.allCases) { d in
                            Text(d.rawValue).tag(d)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(ChambersEditorialTheme.accent)
                    .fixedSize(horizontal: true, vertical: false)
                    .onChange(of: lab.difficultyFilter) { _, _ in lab.selectFilterChanged() }
                }
            }
        }
    }

    private func passageCard(_ passage: LSATPassage) -> some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    ScholarPill(text: passage.subject.uppercased(), tint: ChambersEditorialTheme.accent, monospaced: true)
                    if passage.isComparative {
                        ScholarPill(text: "COMPARATIVE", tint: ChambersEditorialTheme.verified, monospaced: true)
                    }
                    Spacer()
                }
                Text(passage.title)
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                ForEach(passage.paragraphs) { para in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(para.label)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.accent)
                        Text(para.text)
                            .font(ScholarType.body)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            .lineSpacing(4)
                    }
                }
            }
        }
    }

    private func questionCard(_ q: LSATQuestion, position: Int, total: Int) -> some View {
        let picked = lab.selectedChoices[q.id]
        let isRevealed = lab.revealedQuestions.contains(q.id)

        return ScholarCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    ScholarPill(text: q.type, tint: ChambersEditorialTheme.accent)
                    ScholarPill(text: q.difficulty, tint: ChambersEditorialTheme.inkSecondary)
                    Spacer()
                    Text("\(position) / \(total)")
                        .font(ScholarType.monoBold)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }

                if let stimulus = q.stimulus, !stimulus.isEmpty {
                    Text(stimulus)
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineSpacing(4)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Text(q.stem)
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(q.choices.enumerated()), id: \.offset) { idx, choice in
                        let isSelected = picked == idx
                        let isCorrect = idx == q.answerIndex
                        let borderTint: Color = {
                            if isRevealed && isCorrect { return ChambersEditorialTheme.verified }
                            if isRevealed && isSelected && !isCorrect { return ChambersEditorialTheme.danger }
                            if isSelected { return ChambersEditorialTheme.accent }
                            return ChambersEditorialTheme.notesCanvasBorder
                        }()

                        Button {
                            if !isRevealed {
                                lab.selectedChoices[q.id] = idx
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(idx < letters.count ? letters[idx] : "\(idx + 1)")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(isSelected || (isRevealed && isCorrect) ? Color.white : ChambersEditorialTheme.accent)
                                        .frame(width: 26, height: 26)
                                        .background(
                                            (isRevealed && isCorrect)
                                                ? ChambersEditorialTheme.verified
                                                : (isSelected ? ChambersEditorialTheme.accent : ChambersEditorialTheme.paperSubtle),
                                            in: Circle()
                                        )
                                    Text(choice)
                                        .font(ScholarType.body)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                }
                                if isRevealed && idx < q.explanations.count && (isCorrect || isSelected) {
                                    Text(q.explanations[idx])
                                        .font(ScholarType.caption)
                                        .foregroundStyle(isCorrect ? ChambersEditorialTheme.verified : ChambersEditorialTheme.inkSecondary)
                                        .padding(.leading, 36)
                                }
                            }
                            .padding(12)
                            .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(borderTint, lineWidth: isSelected || (isRevealed && isCorrect) ? 1.5 : 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    Button {
                        if lab.currentIndex > 0 { lab.currentIndex -= 1 }
                    } label: {
                        Label("Previous", systemImage: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .disabled(lab.currentIndex == 0)

                    Spacer()

                    if !isRevealed {
                        Button("Check Answer") {
                            lab.revealedQuestions.insert(q.id)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(picked == nil)
                    }

                    Button {
                        if lab.currentIndex + 1 < total { lab.currentIndex += 1 }
                    } label: {
                        Label("Next", systemImage: "chevron.right")
                    }
                    .buttonStyle(.bordered)
                    .disabled(lab.currentIndex + 1 >= total)
                }
                .padding(.top, 4)
            }
        }
    }
}
#endif
