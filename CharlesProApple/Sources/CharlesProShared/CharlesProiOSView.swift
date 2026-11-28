import SwiftUI
import UniformTypeIdentifiers

#if os(iOS) || os(macOS)

// MARK: - Chambers Root View (iPhone, iPad, Mac)
// Build 5 (0.2.0 / 5):
// - Pronounced Baskerville Chambers header with dark Liquid Glass emblem carried into the app
// - Single unified navigation bar (zero duplicate toolbar bars when a PDF is open)
// - Auto-collapses sidebar on PDF open so the reading & writing panes never compress
// - Restored luminous theme palettes (Cobalt Skyline, Twilight Dusk, Emerald Chambers, Oxford Slate, Archival Paper)
// - Clean work surface (removed "Offline · Always Allowed" noise)

private final class ChambersRootUIState: ObservableObject {
    @Published var showAdvancedSettings: Bool = false
    @Published var splitVisibility: NavigationSplitViewVisibility = .all
}

public struct CharlesProAppleRootView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var voice: SterlingVoiceClient
    @StateObject private var uiState = ChambersRootUIState()

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    public init(store: CharlesProMobileStore) {
        self.store = store
        self.voice = store.voice
    }

    public var body: some View {
        Group {
            #if os(iOS)
            if sizeClass == .regular {
                iPadSplitLayout
            } else {
                iPhoneTabLayout
            }
            #else
            iPadSplitLayout
            #endif
        }
        .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        .fileImporter(
            isPresented: $store.showPDFImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                store.importNewOpinionPDF(from: first)
                store.selectedTab = .brief
                uiState.splitVisibility = .detailOnly
            }
        }
        .fileImporter(
            isPresented: $store.showJSONImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                store.importSessionJSONs(from: urls)
            }
        }
    }

    // MARK: - iPhone Layout (Compact Tab Bar)

    private var iPhoneTabLayout: some View {
        TabView(selection: $store.selectedTab) {
            caseDeskTab
                .tabItem { Label(MobileWorkspaceTab.brief.rawValue, systemImage: MobileWorkspaceTab.brief.systemImage) }
                .tag(MobileWorkspaceTab.brief)

            teachTab
                .tabItem { Label(MobileWorkspaceTab.teach.rawValue, systemImage: MobileWorkspaceTab.teach.systemImage) }
                .tag(MobileWorkspaceTab.teach)

            challengeTab
                .tabItem { Label(MobileWorkspaceTab.challenge.rawValue, systemImage: MobileWorkspaceTab.challenge.systemImage) }
                .tag(MobileWorkspaceTab.challenge)

            askSterlingTab
                .tabItem { Label(MobileWorkspaceTab.ask.rawValue, systemImage: MobileWorkspaceTab.ask.systemImage) }
                .tag(MobileWorkspaceTab.ask)

            settingsTab
                .tabItem { Label(MobileWorkspaceTab.desk.rawValue, systemImage: MobileWorkspaceTab.desk.systemImage) }
                .tag(MobileWorkspaceTab.desk)
        }
        .tint(ChambersEditorialTheme.accent)
    }

    // MARK: - iPad / Mac Split Layout (Single Clean Navigation Bar + Auto-Collapsible Sidebar)

    private var iPadSplitLayout: some View {
        NavigationSplitView(columnVisibility: $uiState.splitVisibility) {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                sidebarDeskAndSettings
            }
            .navigationSplitViewColumnWidth(min: 270, ideal: 300, max: 340)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        store.showPDFImporter = true
                    } label: {
                        Label("New Opinion PDF", systemImage: "doc.badge.plus")
                    }
                    .foregroundStyle(ChambersEditorialTheme.accent)
                }
            }
        } detail: {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                VStack(spacing: 0) {
                    Picker("Room", selection: $store.selectedTab) {
                        Text("Case Desk").tag(MobileWorkspaceTab.brief)
                        Text("Teach").tag(MobileWorkspaceTab.teach)
                        Text("Challenge").tag(MobileWorkspaceTab.challenge)
                        Text("Ask Sterling").tag(MobileWorkspaceTab.ask)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 10)

                    // Unified detail router: Guided Brief stays live across Case Desk / Teach / Challenge
                    if store.selectedGuidedBrief != nil && (store.selectedTab == .brief || store.selectedTab == .teach || store.selectedTab == .challenge) {
                        guidedBriefDetailView
                    } else {
                        switch store.selectedTab {
                        case .brief: caseDeskContent
                        case .teach: teachContent
                        case .challenge: challengeContent
                        case .ask: askSterlingContent
                        case .desk: settingsContent
                        }
                    }
                }
            }
            .toolbar {
                if store.selectedRecord != nil && store.selectedGuidedBrief == nil {
                    ToolbarItem(placement: .automatic) {
                        Button("Copy Brief") { store.copySelectedAnalysisForPages() }
                            .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(ChambersEditorialTheme.accent)
    }

    private var activeGuidedRoom: GuidedBriefWorkspaceView.GuidedWorkspaceRoom {
        switch store.selectedTab {
        case .teach: return .teach
        case .challenge: return .challenge
        default: return .brief
        }
    }

    // MARK: - Tab Wrappers (iPhone)

    private var caseDeskTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                caseDeskContent
            }
            .navigationTitle(activeCaseTitle)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        store.showPDFImporter = true
                    } label: {
                        Label("New Opinion PDF", systemImage: "doc.badge.plus")
                    }
                    .foregroundStyle(ChambersEditorialTheme.accent)
                }
            }
        }
    }

    private var activeCaseTitle: String {
        if let brief = store.selectedGuidedBrief {
            return brief.document.title
        }
        if let rec = store.selectedRecord {
            return rec.sourceTitle
        }
        return "Chambers"
    }

    private var teachTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                if store.selectedGuidedBrief != nil {
                    guidedBriefDetailView
                } else {
                    teachContent
                }
            }
            .navigationTitle("Teach")
        }
    }

    private var challengeTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                if store.selectedGuidedBrief != nil {
                    guidedBriefDetailView
                } else {
                    challengeContent
                }
            }
            .navigationTitle("Challenge")
        }
    }

    private var askSterlingTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                askSterlingContent
            }
            .navigationTitle("Ask Sterling")
        }
    }

    private var settingsTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                settingsContent
            }
            .navigationTitle("Settings")
        }
    }

    // MARK: - Case Desk Content (Guided Opinion PDFs + Legacy Brief Fallback)

    @ViewBuilder
    private var guidedBriefDetailView: some View {
        if let selectedId = store.selectedGuidedBriefId,
           let idx = store.guidedBriefs.firstIndex(where: { $0.id == selectedId }) {
            let brief = store.guidedBriefs[idx]
            GuidedBriefWorkspaceView(
                brief: Binding(
                    get: { store.guidedBriefs[idx] },
                    set: { store.guidedBriefs[idx] = $0 }
                ),
                pdfURL: store.pdfURL(for: brief),
                activeRoom: activeGuidedRoom,
                isSterlingAvailable: store.hasConfiguredRemoteHost,
                isBreakingDown: store.isBreakingDownOpinion,
                sterlingStatusMessage: store.sterlingBreakdownStatus,
                sterlingErrorMessage: store.sterlingBreakdownError,
                isVoiceAvailable: voice.hasConfiguredVoiceHost,
                isVoiceActive: voice.state.isActive && voice.activeSourceID == brief.id.uuidString,
                onAskSterlingBreakdown: {
                    Task { await store.runSterlingBreakdown(for: brief.id) }
                },
                onSpeakText: { text in
                    Task {
                        await store.speakWithSterling(
                            text,
                            sourceID: brief.id.uuidString,
                            policy: brief.resolvedPolicyMode,
                            contextLabel: brief.document.title
                        )
                    }
                },
                onStopVoice: {
                    store.stopSterlingVoice()
                },
                onSelectRoom: { room in
                    switch room {
                    case .brief: store.selectedTab = .brief
                    case .teach: store.selectedTab = .teach
                    case .challenge: store.selectedTab = .challenge
                    }
                },
                onPersist: { updated in
                    store.saveGuidedBrief(updated)
                }
            )
        } else {
            emptyCaseDeskCard
        }
    }

    @ViewBuilder
    private var caseDeskContent: some View {
        if store.selectedGuidedBrief != nil {
            guidedBriefDetailView
        } else if let rec = store.selectedRecord {
            legacyBriefContent(for: rec)
        } else {
            emptyCaseDeskCard
        }
    }

    private func legacyBriefContent(for rec: DeferredLearningRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                let unverified = rec.verification.citationResults.filter { !$0.verified }
                ScholarCard(accentBorder: rec.resolvedPolicyMode == .strictNoAI ? ChambersEditorialTheme.caution : nil) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            ScholarEyebrow(text: "Course Policy")
                            Text(rec.resolvedPolicyMode.guidance)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        }
                        Spacer()
                        Picker(
                            "Case Policy",
                            selection: Binding(
                                get: { rec.resolvedPolicyMode },
                                set: { store.updateRecordPolicy($0, for: rec.recordId) }
                            )
                        ) {
                            ForEach(CoursePolicyMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .tint(rec.resolvedPolicyMode == .strictNoAI ? ChambersEditorialTheme.caution : ChambersEditorialTheme.accent)
                    }
                }

                ScholarCard(accentBorder: rec.verification.isPassed ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            ScholarPill(
                                text: rec.verification.isPassed ? "SOURCE CHECK PASSED" : "DIRECT READING CHECK",
                                tint: rec.verification.isPassed ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution,
                                monospaced: true
                            )
                            Spacer()
                            Text("\(rec.verification.citationsVerifiedCount)/\(rec.verification.citationsTotalCount) quotes")
                                .font(ScholarType.mono)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        }
                        if !unverified.isEmpty {
                            ForEach(unverified) { cite in
                                Text("p. \(cite.claimedPage) (\(cite.claimedSpeaker)): “\(cite.quote)”")
                                    .font(ScholarType.quote)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            }
                        }
                    }
                }

                studentNotesCard(for: rec)

                ScholarCard {
                    VStack(alignment: .leading, spacing: 12) {
                        ScholarEyebrow(text: "Structured Case Brief")
                        ForEach(["facts", "issue", "rule", "application", "conclusion"], id: \.self) { key in
                            if let val = rec.analysis.irac[key], !val.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(key.uppercased())
                                        .font(ScholarType.eyebrow)
                                        .foregroundStyle(ChambersEditorialTheme.accent)
                                    Text(val)
                                        .font(ScholarType.body)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                        .lineSpacing(3)
                                }
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Teach Content (Legacy Brief Fallback)

    private var teachContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let rec = store.selectedRecord {
                    ScholarCard {
                        VStack(alignment: .leading, spacing: 10) {
                            ScholarEyebrow(text: "Doctrinal Overview")
                            Text(rec.teachingSession.overview)
                                .font(ScholarType.body)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineSpacing(3)
                            ForEach(Array(rec.teachingSession.controllingPrinciples.enumerated()), id: \.offset) { i, p in
                                Text("\(i + 1). \(p)")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            }
                        }
                    }
                } else {
                    emptyCaseDeskCard
                }
            }
            .padding(16)
        }
    }

    // Clean notes card (removed useless "Offline · Always Allowed" label)
    private func studentNotesCard(for rec: DeferredLearningRecord) -> some View {
        let notesBinding = Binding<String>(
            get: { rec.studentNotes ?? "" },
            set: { store.updateStudentNotes($0, for: rec.recordId) }
        )
        return ScholarCard(accentBorder: ChambersEditorialTheme.accent.opacity(0.65)) {
            VStack(alignment: .leading, spacing: 8) {
                ScholarEyebrow(text: "Your Notes")
                TextField("Write your own case notes and takeaways...", text: notesBinding, axis: .vertical)
                    .font(ScholarType.body)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(3...8)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ChambersEditorialTheme.notesCanvasFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                            )
                    )
            }
        }
    }

    // MARK: - Challenge Content (Legacy Brief Socratic Cold-Call)

    private var challengeContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let blocked = store.challengePolicyDecision.blockedMessage {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lock.shield.fill")
                                .foregroundStyle(ChambersEditorialTheme.caution)
                            Text(blocked)
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                    }
                }
                if let err = store.errorMessage, err != store.challengePolicyDecision.blockedMessage {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(err)
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }
                }

                if let rec = store.selectedRecord {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            ScholarEyebrow(text: "Socratic Cold-Call Desk")
                            Text(rec.sourceTitle)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button {
                            Task { await store.generateFreshHypothetical() }
                        } label: {
                            HStack(spacing: 6) {
                                if store.isGeneratingHypo {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Image(systemName: "bolt.shield")
                                }
                                Text(store.isGeneratingHypo ? "Crafting..." : "New Hypothetical")
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .font(ScholarType.caption)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(ChambersEditorialTheme.accent))
                        }
                        .disabled(store.isGeneratingHypo || store.busyQuestionId != nil)
                    }
                    .padding(.horizontal, 2)

                    ForEach(rec.teachingSession.socraticQuestions) { q in
                        challengeQuestionCard(q, record: rec)
                    }
                } else {
                    emptyCaseDeskCard
                }
            }
            .padding(16)
        }
    }

    private func challengeQuestionCard(_ q: SocraticQuestionDTO, record: DeferredLearningRecord) -> some View {
        let draftBinding = Binding<String>(
            get: { store.challengeDrafts[q.questionId] ?? "" },
            set: { store.challengeDrafts[q.questionId] = $0 }
        )
        let latestSavedFeedback = record.socraticHistory.last(where: { $0.questionId == q.questionId })?.evaluation.feedback
        let activeFeedback = store.challengeFeedback[q.questionId] ?? latestSavedFeedback
        let isSubmittingThis = store.busyQuestionId == q.questionId

        return ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ScholarPill(text: q.stage, tint: ChambersEditorialTheme.accent, monospaced: true)
                    Spacer()
                    Text("p. \(q.anchorPage)")
                        .font(ScholarType.mono)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }

                Text(q.prompt)
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                TextField("Type your 2–3 sentence cold-call answer...", text: draftBinding, axis: .vertical)
                    .font(ScholarType.body)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(2...6)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ChambersEditorialTheme.notesCanvasFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                            )
                    )

                HStack {
                    DisclosureGroup("Show Model Guidance") {
                        Text(formattedMarkdown(q.modelGuidance))
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            .padding(.top, 4)
                    }
                    .font(ScholarType.caption)
                    .tint(ChambersEditorialTheme.accent)

                    Spacer(minLength: 10)

                    Button {
                        Task { await store.submitChallengeAnswer(for: q) }
                    } label: {
                        Text(isSubmittingThis ? "Evaluating..." : "Submit")
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(ChambersEditorialTheme.accent))
                    }
                    .disabled(
                        isSubmittingThis
                        || store.busyQuestionId != nil
                        || draftBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }

                if let feedback = activeFeedback, !feedback.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            ScholarEyebrow(text: "Sterling's Critique")
                            Spacer()
                            voiceControlButtons(
                                text: feedback,
                                sourceID: "critique-\(q.questionId)",
                                policy: record.resolvedPolicyMode,
                                contextLabel: record.sourceTitle
                            )
                        }
                        Text(formattedMarkdown(feedback))
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            .lineSpacing(3)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ChambersEditorialTheme.notesCanvasFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ChambersEditorialTheme.accent.opacity(0.42), lineWidth: 1)
                            )
                    )
                }
            }
        }
    }

    // MARK: - Ask Sterling Content (MacBook Pro 30B -> OMEN 8B + British Voice)

    private var askSterlingContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let rec = store.selectedRecord {
                    ScholarCard(padding: 12) {
                        Toggle(isOn: $store.includeActiveCaseContext) {
                            Text("Ground in active case: \(rec.sourceTitle)")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineLimit(1)
                        }
                        .tint(ChambersEditorialTheme.accent)
                    }
                }
                if let blocked = store.directAskPolicyDecision.blockedMessage {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "lock.shield.fill")
                                .foregroundStyle(ChambersEditorialTheme.caution)
                            Text(blocked)
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                    }
                }
                if let err = store.errorMessage, err != store.directAskPolicyDecision.blockedMessage {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(err)
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }
                }
                if let voiceErr = voice.errorMessage {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(voiceErr)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }
                }

                ForEach(store.directMessages) { msg in
                    ScholarCard(accentBorder: msg.isUser ? nil : ChambersEditorialTheme.accent) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                ScholarEyebrow(text: msg.isUser ? "You" : "Sterling")
                                Spacer()
                                if let eng = msg.engineLabel {
                                    Text(eng)
                                        .font(ScholarType.mono)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                }
                                if !msg.isUser {
                                    voiceControlButtons(
                                        text: msg.text,
                                        sourceID: msg.id.uuidString,
                                        policy: store.selectedRecord?.resolvedPolicyMode ?? store.workspacePolicy,
                                        contextLabel: store.selectedRecord?.sourceTitle
                                    )
                                }
                            }
                            Text(formattedMarkdown(msg.text))
                                .font(ScholarType.body)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineSpacing(3)
                        }
                    }
                }

                ScholarCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Ask Sterling a legal or study question...", text: $store.directPrompt, axis: .vertical)
                            .font(ScholarType.body)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            .lineLimit(2...6)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(ChambersEditorialTheme.notesCanvasFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                                    )
                            )

                        HStack {
                            Text(voice.state.isActive ? voice.state.label : store.statusMessage)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                            Spacer()
                            Button {
                                Task { await store.sendDirectAsk() }
                            } label: {
                                Text(store.isBusy ? "Sending..." : "Ask Sterling")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(ChambersEditorialTheme.accent))
                            }
                            .disabled(store.isBusy || store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func voiceControlButtons(
        text: String,
        sourceID: String,
        policy: CoursePolicyMode,
        contextLabel: String?
    ) -> some View {
        if voice.hasConfiguredVoiceHost && policy != .strictNoAI {
            if voice.activeSourceID == sourceID && voice.state.isActive {
                HStack(spacing: 8) {
                    Button {
                        voice.togglePauseResume()
                    } label: {
                        Image(systemName: {
                            if case .paused = voice.state { return "play.fill" }
                            return "pause.fill"
                        }())
                        .font(.caption)
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.stopSterlingVoice()
                    } label: {
                        Image(systemName: "stop.fill")
                            .font(.caption)
                            .foregroundStyle(ChambersEditorialTheme.caution)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button {
                    Task {
                        await store.speakWithSterling(
                            text,
                            sourceID: sourceID,
                            policy: policy,
                            contextLabel: contextLabel
                        )
                    }
                } label: {
                    Label("Listen", systemImage: "speaker.wave.2.fill")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func formattedMarkdown(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }

    // MARK: - Sidebar (Pronounced Dark-Glass Brand Header + Opinion Library + Settings)

    private var sidebarDeskAndSettings: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ChambersBrandHeader()
                    .padding(.top, 4)
                    .padding(.bottom, 2)

                opinionLibraryCard
                settingsBlocks
            }
            .padding(16)
        }
    }

    private var settingsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ChambersBrandHeader()
                    .padding(.top, 4)
                opinionLibraryCard
                settingsBlocks
            }
            .padding(16)
        }
    }

    private var opinionLibraryCard: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ScholarEyebrow(text: "Opinion Library")
                    Spacer()
                    Button {
                        store.showPDFImporter = true
                    } label: {
                        Label("New PDF", systemImage: "doc.badge.plus")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.accent)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if store.guidedBriefs.isEmpty {
                    Text("Import any court opinion PDF to read, highlight, and break down with Sterling.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                } else {
                    ForEach(store.guidedBriefs) { brief in
                        Button {
                            store.selectedGuidedBriefId = brief.id
                            store.selectedTab = .brief
                            uiState.splitVisibility = .detailOnly
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(brief.document.title)
                                        .font(ScholarType.bodyMedium)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                        .lineLimit(1)
                                    Text("\(brief.document.pageCount) pages · \(brief.completedRequiredStepCount)/\(brief.totalRequiredStepCount) steps")
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                }
                                Spacer()
                                if let breakdown = brief.sterlingBreakdown {
                                    Text("\(breakdown.verifiedChunkCount) VERIFIED")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(ChambersEditorialTheme.verified)
                                } else {
                                    Text("PDF")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(ChambersEditorialTheme.accent)
                                }
                            }
                            .padding(.vertical, 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var settingsBlocks: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Appearance & Backdrop")
                Picker(
                    "Backdrop",
                    selection: Binding(
                        get: { store.backdropStyle },
                        set: { store.setBackdropStyle($0) }
                    )
                ) {
                    ForEach(ChambersBackdropStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .pickerStyle(.menu)
                .tint(ChambersEditorialTheme.accent)
                Text("Oxford Editorial typography (Baskerville & Avenir Next) over luminous glass.")
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }
        }

        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Academic Integrity Policy")
                Picker(
                    "Workspace Policy",
                    selection: Binding(
                        get: { store.workspacePolicy },
                        set: { store.setWorkspacePolicy($0) }
                    )
                ) {
                    ForEach(CoursePolicyMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .tint(store.workspacePolicy == .strictNoAI ? ChambersEditorialTheme.caution : ChambersEditorialTheme.accent)
                Text(store.workspacePolicy.guidance)
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }
        }

        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Optional AI Service (Sterling)")
                styledHostField(
                    placeholder: "Primary HTTPS Host (MacBook Pro 30B)",
                    text: $store.config.primaryURL,
                    isURL: true
                )
                styledHostField(
                    placeholder: "Backup HTTPS Host (OMEN 8B, optional)",
                    text: $store.config.fallbackURL,
                    isURL: true
                )
                SecureField("Access Token (optional)", text: $store.config.bearerToken)
                    .font(ScholarType.mono)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ChambersEditorialTheme.notesCanvasFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                            )
                    )

                HStack(spacing: 12) {
                    Button("Save Settings") {
                        store.saveConfig()
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.accent)

                    Button(store.isTestingConnection ? "Testing..." : "Test Connection") {
                        Task { await store.testConnection() }
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .disabled(store.isTestingConnection)
                }
                .padding(.top, 2)

                if let conn = store.connectionStatus {
                    Text(conn)
                        .font(ScholarType.caption)
                        .foregroundStyle(conn.contains("Connected") ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution)
                }
            }
        }

        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Sterling's Voice (British Baritone)")
                styledHostField(
                    placeholder: "Primary Voice URL (…/parallm-voice)",
                    text: $voice.config.primaryVoiceURL,
                    isURL: true
                )
                styledHostField(
                    placeholder: "Backup Voice URL (OMEN …/parallm-voice)",
                    text: $voice.config.fallbackVoiceURL,
                    isURL: true
                )
                SecureField("Voice Bridge Token (X-Charles-Voice-Token)", text: $voice.config.voiceToken)
                    .font(ScholarType.mono)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(ChambersEditorialTheme.notesCanvasFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                            )
                    )

                Stepper(
                    value: $voice.config.playbackRate,
                    in: 0.85...1.30,
                    step: 0.02
                ) {
                    Text(String(format: "Delivery Speed: %.2fx", voice.config.playbackRate))
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

                HStack(spacing: 12) {
                    Button("Save Voice Settings") {
                        voice.saveConfig()
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.accent)

                    Button(voice.isTestingConnection ? "Verifying..." : "Verify Voice Bridge") {
                        Task { await voice.testVoiceConnection() }
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .disabled(voice.isTestingConnection)
                }
                .padding(.top, 2)

                if let status = voice.statusMessage {
                    Text(status)
                        .font(ScholarType.caption)
                        .foregroundStyle(status.contains("Ready") ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution)
                }
            }
        }

        // Legacy .json session import moved out of the front page into Settings -> Advanced
        ScholarCard {
            DisclosureGroup("Advanced · Legacy Session Import", isExpanded: $uiState.showAdvancedSettings) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Import archived desktop study sessions or clear cached legacy briefs.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                    HStack(spacing: 12) {
                        Button("Import Legacy Session") {
                            store.showJSONImporter = true
                        }
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.accent)

                        if !store.records.isEmpty {
                            Button("Archive All") {
                                store.archiveAllSessions()
                            }
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        }
                    }

                    if !store.records.isEmpty {
                        ForEach(store.records) { rec in
                            Button {
                                store.selectedGuidedBriefId = nil
                                store.selectedRecordId = rec.recordId
                                store.selectedTab = .brief
                            } label: {
                                HStack {
                                    Text(rec.sourceTitle)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(rec.verification.isPassed ? "VERIFIED" : "CHECK")
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(rec.verification.isPassed ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution)
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, 8)
            }
            .font(ScholarType.subhead)
            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            .tint(ChambersEditorialTheme.accent)
        }
    }

    @ViewBuilder
    private func styledHostField(placeholder: String, text: Binding<String>, isURL: Bool) -> some View {
        let base = TextField(placeholder, text: text)
            .font(ScholarType.mono)
            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(ChambersEditorialTheme.notesCanvasFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                    )
            )
        #if os(iOS)
        if isURL {
            base
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
        } else {
            base.textInputAutocapitalization(.never)
        }
        #else
        base
        #endif
    }

    // Front-page empty state: dark-glass Chambers emblem + zero .json jargon
    private var emptyCaseDeskCard: some View {
        ScrollView {
            ScholarCard {
                VStack(alignment: .leading, spacing: 14) {
                    ChambersBrandHeader()
                    Text("Open a new court opinion.")
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("Import any opinion PDF to annotate, brief step by step, or ask Sterling for an on-the-fly breakdown with verified verbatim chunks and human-review flags.")
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)

                    HStack(spacing: 12) {
                        Button {
                            store.showPDFImporter = true
                        } label: {
                            Label("New Opinion PDF", systemImage: "doc.badge.plus")
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(ChambersEditorialTheme.accent))
                        }

                        Button("Ask Sterling") {
                            store.selectedTab = .ask
                        }
                        .font(ScholarType.bodyMedium)
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(16)
        }
    }
}
#endif
