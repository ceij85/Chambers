import Combine
import Foundation
import SwiftUI

// MARK: - LSAT Study Lab (75-Question Starter Bank + Progression + Dynamic Question Generator)
// Loads chambers_lsat_content_pack_v1.json directly from Bundle.module (100% offline),
// tracks per-type mastery progression, supports Timed Drill isolation, and generates new
// calibrated Logical Reasoning drills via Earl Grey when connected.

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

    public init(
        id: String,
        type: String,
        difficulty: String,
        stem: String,
        choices: [String],
        answerIndex: Int,
        explanations: [String],
        stimulus: String? = nil,
        passageID: String? = nil
    ) {
        self.id = id
        self.type = type
        self.difficulty = difficulty
        self.stem = stem
        self.choices = choices
        self.answerIndex = answerIndex
        self.explanations = explanations
        self.stimulus = stimulus
        self.passageID = passageID
    }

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

    public static func parseGeneratedQuestion(from raw: String, fallbackType: String, fallbackDifficulty: String) -> LSATQuestion? {
        var cleaned = raw.replacingOccurrences(of: #"<think>[\s\S]*?</think>"#, with: "", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              start < end,
              let data = String(cleaned[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let stimulus = (obj["stimulus"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let stem = (obj["stem"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let choices = (obj["choices"] as? [String])?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } ?? []
        let answerIndex = (obj["answer_index"] as? Int) ?? (obj["answerIndex"] as? Int) ?? -1
        let explanations = (obj["explanations"] as? [String])?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? []

        guard !stimulus.isEmpty,
              !stem.isEmpty,
              choices.count == 5,
              (0..<5).contains(answerIndex) else {
            return nil
        }

        let qType = (obj["type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let qDiff = (obj["difficulty"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return LSATQuestion(
            id: "GEN-\(UUID().uuidString.prefix(8))",
            type: (qType?.isEmpty == false ? qType! : fallbackType),
            difficulty: (qDiff?.isEmpty == false ? qDiff! : fallbackDifficulty),
            stem: stem,
            choices: choices,
            answerIndex: answerIndex,
            explanations: explanations,
            stimulus: stimulus,
            passageID: nil
        )
    }
}

public enum LSATSectionFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case logicalReasoning = "Logical Reasoning"
    case readingComp = "Reading Comp"
    case generated = "Generated"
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
    @Published var customQuestions: [LSATQuestion] = []
    @Published var sectionFilter: LSATSectionFilter = .all
    @Published var difficultyFilter: LSATDifficultyFilter = .all
    @Published var currentIndex: Int = 0
    @Published var selectedChoices: [String: Int] = [:]
    @Published var revealedQuestions: Set<String> = []
    @Published var isGeneratingQuestion: Bool = false
    @Published var generatorError: String?
    @Published var targetGenerationType: String = "Auto (Weakest)"
    @Published var timedDrillActive: Bool = false
    @Published var timedRemainingSeconds: Int = 15 * 60

    private static let selectedKey = "chambers_lsat_selected_v1"
    private static let revealedKey = "chambers_lsat_revealed_v1"
    private var timerCancellable: AnyCancellable?

    private var customQuestionsURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("CharlesProSessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("CustomLSATQuestions.json")
    }

    init() {
        self.pack = LSATBankLoader.loadBundledPack()
        loadProgressAndCustomQuestions()
    }

    var allQuestions: [LSATQuestion] {
        customQuestions + (pack?.questions ?? [])
    }

    var filteredQuestions: [LSATQuestion] {
        allQuestions.filter { q in
            let matchesSection: Bool
            switch sectionFilter {
            case .all: matchesSection = true
            case .logicalReasoning: matchesSection = !q.isReadingComp
            case .readingComp: matchesSection = q.isReadingComp
            case .generated: matchesSection = q.id.hasPrefix("GEN-")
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
        revealedQuestions.filter { qid in
            guard let q = allQuestions.first(where: { $0.id == qid }),
                  let picked = selectedChoices[qid] else { return false }
            return picked == q.answerIndex
        }.count
    }

    var masteryTierLabel: String {
        guard answeredCount >= 5 else { return "Stage I · Diagnostic" }
        let rate = Double(correctCount) / Double(max(1, answeredCount))
        if rate >= 0.80 && answeredCount >= 15 { return "Stage III · 170+ Challenge" }
        if rate >= 0.65 { return "Stage II · Core Mastery" }
        return "Stage I · Foundation"
    }

    var recommendedNextDifficulty: String {
        guard answeredCount >= 5 else { return "Foundation" }
        let rate = Double(correctCount) / Double(max(1, answeredCount))
        if rate >= 0.80 { return "Challenge" }
        if rate >= 0.60 { return "Core" }
        return "Foundation"
    }

    var weakestQuestionType: String {
        var totals: [String: (correct: Int, count: Int)] = [:]
        for qid in revealedQuestions {
            guard let q = allQuestions.first(where: { $0.id == qid }), !q.isReadingComp else { continue }
            var bucket = totals[q.type] ?? (0, 0)
            bucket.count += 1
            if selectedChoices[qid] == q.answerIndex { bucket.correct += 1 }
            totals[q.type] = bucket
        }
        let sorted = totals.sorted { lhs, rhs in
            let lRate = Double(lhs.value.correct) / Double(max(1, lhs.value.count))
            let rRate = Double(rhs.value.correct) / Double(max(1, rhs.value.count))
            return lRate < rRate
        }
        return sorted.first?.key ?? "Flaw"
    }

    func selectFilterChanged() {
        currentIndex = 0
    }

    func recordChoice(_ idx: Int, for questionID: String) {
        selectedChoices[questionID] = idx
        UserDefaults.standard.set(selectedChoices, forKey: Self.selectedKey)
    }

    func revealAnswer(for questionID: String) {
        revealedQuestions.insert(questionID)
        UserDefaults.standard.set(Array(revealedQuestions), forKey: Self.revealedKey)
    }

    func toggleTimedDrill(minutes: Int = 15) {
        if timedDrillActive {
            timedDrillActive = false
            timerCancellable?.cancel()
            timerCancellable = nil
        } else {
            timedRemainingSeconds = minutes * 60
            timedDrillActive = true
            timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
                .autoconnect()
                .sink { [weak self] _ in
                    guard let self else { return }
                    if self.timedRemainingSeconds > 0 {
                        self.timedRemainingSeconds -= 1
                    } else {
                        self.timedDrillActive = false
                        self.timerCancellable?.cancel()
                        self.timerCancellable = nil
                    }
                }
        }
    }

    var formattedTimedRemaining: String {
        String(format: "%02d:%02d", timedRemainingSeconds / 60, timedRemainingSeconds % 60)
    }

    func generateNewQuestion(using store: CharlesProMobileStore) async {
        generatorError = nil
        isGeneratingQuestion = true
        defer { isGeneratingQuestion = false }

        let chosenType = targetGenerationType == "Auto (Weakest)" ? weakestQuestionType : targetGenerationType
        let chosenDiff = difficultyFilter == .all ? recommendedNextDifficulty : difficultyFilter.rawValue

        let systemPrompt = """
        You write rigorous, original LSAT-style Logical Reasoning practice questions (never copy real LSAC items).
        Return ONLY valid JSON with exact keys:
        {
          "type": "\(chosenType)",
          "difficulty": "\(chosenDiff)",
          "stimulus": "A tight, realistic 3-5 sentence logical argument with clear premises and conclusion.",
          "stem": "Standard LSAT question stem matching \(chosenType).",
          "choices": ["Option A", "Option B", "Option C", "Option D", "Option E"],
          "answer_index": 0,
          "explanations": ["Why A is right or wrong", "Why B...", "Why C...", "Why D...", "Why E..."]
        }
        Ensure exactly 1 unambiguously correct answer and 4 distinct, plausible distractors.
        """
        let userPrompt = "Generate 1 new \(chosenDiff)-level LSAT Logical Reasoning question testing \(chosenType)."

        do {
            let raw = try await store.requestEarlGreyCompletion(
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                maxTokens: 1400,
                timeoutInterval: 90
            )
            guard let newQ = LSATBankLoader.parseGeneratedQuestion(
                from: raw,
                fallbackType: chosenType,
                fallbackDifficulty: chosenDiff
            ) else {
                generatorError = "Earl Grey returned an incomplete question format. Please try again."
                return
            }
            customQuestions.insert(newQ, at: 0)
            saveCustomQuestions()
            sectionFilter = .all
            difficultyFilter = .all
            currentIndex = 0
        } catch {
            generatorError = error.localizedDescription
        }
    }

    private func loadProgressAndCustomQuestions() {
        if let savedChoices = UserDefaults.standard.dictionary(forKey: Self.selectedKey) as? [String: Int] {
            selectedChoices = savedChoices
        }
        if let savedRevealed = UserDefaults.standard.stringArray(forKey: Self.revealedKey) {
            revealedQuestions = Set(savedRevealed)
        }
        if let data = try? Data(contentsOf: customQuestionsURL),
           let decoded = try? JSONDecoder().decode([LSATQuestion].self, from: data) {
            customQuestions = decoded
        }
    }

    private func saveCustomQuestions() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(customQuestions) {
            try? data.write(to: customQuestionsURL, options: .atomic)
        }
    }
}

#if os(iOS) || os(macOS)
public struct LSATStudyLabView: View {
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    private let store: CharlesProMobileStore?
    @StateObject private var lab = LSATStudyLabState()
    private let letters = ["A", "B", "C", "D", "E"]
    private let generationTypes = [
        "Auto (Weakest)", "Flaw", "Weaken", "Strengthen",
        "Necessary Assumption", "Sufficient Assumption", "Principle", "Paradox"
    ]

    public init(store: CharlesProMobileStore? = nil) {
        self.store = store
    }

    private var themeAccent: Color { backdropStyle.themeAccent }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard

                if let err = lab.generatorError {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(err)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.caution)
                    }
                }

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
            .frame(maxWidth: 1020, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
        .chambersKeyboardDismissToolbar()
    }

    private var headerCard: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        titleBlock
                        Spacer()
                        scoreBadges
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        titleBlock
                        scoreBadges
                    }
                }

                // Mastery Progression Bar
                let totalBank = max(1, lab.allQuestions.count)
                ProgressView(value: Double(lab.answeredCount), total: Double(totalBank))
                    .tint(themeAccent)

                HStack {
                    Text("\(lab.answeredCount)/\(totalBank) drilled · Focus area: \(lab.weakestQuestionType)")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    Spacer()
                    Button {
                        lab.toggleTimedDrill(minutes: 15)
                    } label: {
                        Label(
                            lab.timedDrillActive ? "Timed: \(lab.formattedTimedRemaining)" : "15m Timed Drill",
                            systemImage: lab.timedDrillActive ? "timer" : "stopwatch"
                        )
                        .font(ScholarType.caption.weight(.semibold))
                        .foregroundStyle(lab.timedDrillActive ? ChambersEditorialTheme.caution : themeAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .chambersGlassAction(tint: lab.timedDrillActive ? ChambersEditorialTheme.caution : themeAccent)
                    }
                    .buttonStyle(.plain)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        sectionPicker
                        difficultyPicker
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        sectionPicker
                        difficultyPicker
                    }
                }

                if let store, !lab.timedDrillActive, store.workspacePolicy != .strictNoAI {
                    HStack(spacing: 10) {
                        Picker("Type", selection: $lab.targetGenerationType) {
                            ForEach(generationTypes, id: \.self) { t in
                                Text(t).tag(t)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(ChambersEditorialTheme.inkSecondary)

                        Spacer()

                        Button {
                            Task { await lab.generateNewQuestion(using: store) }
                        } label: {
                            HStack(spacing: 6) {
                                if lab.isGeneratingQuestion {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "plus.circle.fill")
                                }
                                Text(lab.isGeneratingQuestion ? "Generating..." : "New Question")
                            }
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .chambersGlassAction(prominent: true, tint: themeAccent)
                        }
                        .buttonStyle(.plain)
                        .disabled(lab.isGeneratingQuestion || !store.hasConfiguredRemoteHost)
                    }
                } else if lab.timedDrillActive {
                    Text("Timed Drill active — answer explanations and AI generation stay hidden until the timer stops.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.caution)
                }
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            ScholarEyebrow(text: lab.masteryTierLabel)
            Text("LSAT Study Lab")
                .font(ScholarType.displayTitle)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
        }
    }

    private var scoreBadges: some View {
        HStack(spacing: 8) {
            if !lab.customQuestions.isEmpty {
                ScholarPill(
                    text: "+\(lab.customQuestions.count) Generated",
                    tint: ChambersEditorialTheme.accent,
                    monospaced: true
                )
            }
            if lab.answeredCount > 0 {
                let pct = Int((Double(lab.correctCount) / Double(lab.answeredCount)) * 100.0)
                ScholarPill(
                    text: "\(lab.correctCount)/\(lab.answeredCount) (\(pct)%)",
                    tint: ChambersEditorialTheme.verified,
                    monospaced: true
                )
            }
        }
    }

    private var sectionPicker: some View {
        Picker("Section", selection: $lab.sectionFilter) {
            ForEach(LSATSectionFilter.allCases) { s in
                Text(s.rawValue).tag(s)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: lab.sectionFilter) { _, _ in lab.selectFilterChanged() }
    }

    private var difficultyPicker: some View {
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
                                lab.recordChoice(idx, for: q.id)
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
                                if !lab.timedDrillActive && isRevealed && idx < q.explanations.count && (isCorrect || isSelected) {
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

                ChambersGlassContainer(spacing: 10) {
                    HStack {
                        Button {
                            if lab.currentIndex > 0 { lab.currentIndex -= 1 }
                        } label: {
                            Label("Previous", systemImage: "chevron.left")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .chambersGlassAction()
                        }
                        .buttonStyle(.plain)
                        .disabled(lab.currentIndex == 0)

                        Spacer()

                        if !isRevealed && !lab.timedDrillActive {
                            Button {
                                lab.revealAnswer(for: q.id)
                            } label: {
                                Text("Check Answer")
                                    .font(ScholarType.subhead.weight(.semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .chambersGlassAction(prominent: true, tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(picked == nil)
                        }

                        Button {
                            if lab.currentIndex + 1 < total { lab.currentIndex += 1 }
                        } label: {
                            Label("Next", systemImage: "chevron.right")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .chambersGlassAction()
                        }
                        .buttonStyle(.plain)
                        .disabled(lab.currentIndex + 1 >= total)
                    }
                }
                .padding(.top, 4)
            }
        }
    }
}
#endif
