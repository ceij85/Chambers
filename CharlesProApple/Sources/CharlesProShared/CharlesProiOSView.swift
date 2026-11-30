import SwiftUI
import UniformTypeIdentifiers

#if os(iOS) || os(macOS)

// MARK: - Chambers Root View (iPhone, iPad, Mac)
// Build 6 (0.2.0 / 6):
// - Commercial-scale Welcome Screen (Home) with midnight-navy Liquid Glass Chambers emblem
// - Clean navigation-only sidebar on iPad/Mac (all Settings moved to dedicated Settings view, zero duplicate New PDF buttons)
// - Restored LSAT Study Lab (75-question offline bank) & Zen Studio (focus timer)
// - Ask Sterling grounded in active Case Desk opinion or selectable saved analysis (reuses saved breakdown without re-parsing PDF)
// - Clear Case Desk rooms: Brief | Own Words | Socratic Drill (with live Sterling cross-examination)

private final class ChambersRootUIState: ObservableObject {
    @Published var showAdvancedSettings: Bool = false
    @Published var splitVisibility: NavigationSplitViewVisibility = .all
}

public struct CharlesProAppleRootView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var voice: SterlingVoiceClient
    @StateObject private var uiState = ChambersRootUIState()
    @StateObject private var voiceService = EarlGreyVoiceService()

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
        .environmentObject(voiceService)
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

    // MARK: - iPhone Layout (5 Clean Tabs: Home, Case Desk, Ask Sterling, LSAT Lab, Settings)

    private var iPhoneTabSelection: Binding<MobileWorkspaceTab> {
        Binding(
            get: {
                switch store.selectedTab {
                case .brief, .teach, .challenge: return .brief
                case .zen: return .home
                default: return store.selectedTab
                }
            },
            set: { newValue in
                store.selectedTab = newValue
            }
        )
    }

    private var iPhoneTabLayout: some View {
        TabView(selection: iPhoneTabSelection) {
            homeTab
                .tabItem { Label(MobileWorkspaceTab.home.rawValue, systemImage: MobileWorkspaceTab.home.systemImage) }
                .tag(MobileWorkspaceTab.home)

            caseDeskTab
                .tabItem { Label(MobileWorkspaceTab.brief.rawValue, systemImage: MobileWorkspaceTab.brief.systemImage) }
                .tag(MobileWorkspaceTab.brief)

            askSterlingTab
                .tabItem { Label(MobileWorkspaceTab.ask.rawValue, systemImage: MobileWorkspaceTab.ask.systemImage) }
                .tag(MobileWorkspaceTab.ask)

            lsatTab
                .tabItem { Label(MobileWorkspaceTab.lsat.rawValue, systemImage: MobileWorkspaceTab.lsat.systemImage) }
                .tag(MobileWorkspaceTab.lsat)

            settingsTab
                .tabItem { Label(MobileWorkspaceTab.desk.rawValue, systemImage: MobileWorkspaceTab.desk.systemImage) }
                .tag(MobileWorkspaceTab.desk)
        }
        .tint(ChambersEditorialTheme.accent)
    }

    // MARK: - iPad / Mac Split Layout (Clean Navigation-Only Sidebar + Commercial Welcome Screen)

    private var isInCaseDeskRooms: Bool {
        store.selectedTab == .brief || store.selectedTab == .teach || store.selectedTab == .challenge
    }

    private var iPadSplitLayout: some View {
        NavigationSplitView(columnVisibility: $uiState.splitVisibility) {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                navigationSidebar
            }
            .navigationSplitViewColumnWidth(min: 250, ideal: 280, max: 320)
        } detail: {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                VStack(spacing: 0) {
                    if isInCaseDeskRooms && (store.selectedGuidedBrief != nil || store.selectedRecord != nil) {
                        caseDeskRoomBar
                    }

                    switch store.selectedTab {
                    case .home:
                        welcomeHomeView
                    case .brief, .teach, .challenge:
                        if store.selectedGuidedBrief != nil {
                            guidedBriefDetailView
                        } else if store.selectedTab == .brief {
                            caseDeskContent
                        } else if store.selectedTab == .teach {
                            teachContent
                        } else {
                            challengeContent
                        }
                    case .ask:
                        askSterlingContent
                    case .lsat:
                        LSATStudyLabView()
                    case .zen:
                        ZenStudioView()
                    case .desk:
                        settingsContent
                    }
                }
            }
            .toolbar {
                if isInCaseDeskRooms && store.selectedRecord != nil && store.selectedGuidedBrief == nil {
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

    private var caseDeskRoomBar: some View {
        Picker("Case Desk Room", selection: $store.selectedTab) {
            Text("Brief").tag(MobileWorkspaceTab.brief)
            Text("Own Words").tag(MobileWorkspaceTab.teach)
            Text("Socratic Drill").tag(MobileWorkspaceTab.challenge)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var activeGuidedRoom: GuidedBriefWorkspaceView.GuidedWorkspaceRoom {
        switch store.selectedTab {
        case .teach: return .teach
        case .challenge: return .challenge
        default: return .brief
        }
    }

    // MARK: - Clean Navigation-Only Sidebar (Zero Settings Clutter, Single New PDF Action)

    private var sidebarDestinations: [MobileWorkspaceTab] {
        [.home, .brief, .ask, .lsat, .zen, .desk]
    }

    private var navigationSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ChambersBrandHeader(large: false)
                    .padding(.top, 6)
                    .padding(.horizontal, 4)

                ScholarCard(padding: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        ScholarEyebrow(text: "Chambers")
                            .padding(.horizontal, 8)
                            .padding(.top, 4)
                            .padding(.bottom, 4)

                        ForEach(sidebarDestinations) { tab in
                            let isSelected = (tab == .brief && isInCaseDeskRooms) || store.selectedTab == tab
                            Button {
                                store.selectedTab = tab
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: tab.systemImage)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(width: 22)
                                        .foregroundStyle(isSelected ? ChambersEditorialTheme.accent : ChambersEditorialTheme.inkSecondary)
                                    Text(tab.rawValue)
                                        .font(isSelected ? ScholarType.bodyMedium : ScholarType.body)
                                        .foregroundStyle(isSelected ? ChambersEditorialTheme.inkPrimary : ChambersEditorialTheme.inkSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(isSelected ? ChambersEditorialTheme.accent.opacity(0.18) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                opinionLibraryCard
            }
            .padding(16)
        }
    }

    // MARK: - Commercial Welcome / Splash Screen

    private var welcomeHomeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    ChambersBrandHeader(large: true)
                    Text("A calm, rigorous study desk for legal reading, Socratic cross-examination with Sterling, LSAT drills, and deep focus.")
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(4)
                        .frame(maxWidth: 640, alignment: .leading)
                }
                .padding(.top, 8)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 260, maximum: 420), spacing: 16)],
                    spacing: 16
                ) {
                    welcomeBranchCard(
                        eyebrow: "Case Briefing",
                        title: "Case Desk",
                        subtitle: store.guidedBriefs.isEmpty
                            ? "Import a court opinion PDF to read, pin verbatim quotes, brief step by step, and run Sterling Bridge."
                            : "\(store.guidedBriefs.count) open \(store.guidedBriefs.count == 1 ? "opinion" : "opinions") ready for reading, synthesis, and Socratic drill.",
                        systemImage: "doc.text.magnifyingglass",
                        accent: ChambersEditorialTheme.accent
                    ) {
                        store.selectedTab = .brief
                        if store.selectedGuidedBrief != nil {
                            uiState.splitVisibility = .detailOnly
                        }
                    }

                    welcomeBranchCard(
                        eyebrow: "AI Legal Tutor",
                        title: "Ask Sterling",
                        subtitle: "Discuss \(store.resolvedAskContextLabel) or choose any saved analysis—Sterling reuses your existing brief without re-reading the PDF.",
                        systemImage: "bubble.left.and.text.bubble.right",
                        accent: ChambersEditorialTheme.accent
                    ) {
                        store.selectedTab = .ask
                    }

                    welcomeBranchCard(
                        eyebrow: "Offline Practice Bank",
                        title: "LSAT Study Lab",
                        subtitle: "75 Logical Reasoning & Reading Comprehension drills with 5 full passages and instant choice-by-choice explanations.",
                        systemImage: "graduationcap",
                        accent: ChambersEditorialTheme.verified
                    ) {
                        store.selectedTab = .lsat
                    }

                    welcomeBranchCard(
                        eyebrow: "Breathing & Deep Work",
                        title: "Zen Studio",
                        subtitle: "Guided breathing protocols for calming, resetting, grounding, and focusing—paired with calm study timer intervals.",
                        systemImage: "leaf",
                        accent: ChambersEditorialTheme.verified
                    ) {
                        store.selectedTab = .zen
                    }
                }

                ScholarCard(padding: 14) {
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
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            store.selectedTab = .desk
                        } label: {
                            Label("Settings & Servers", systemImage: "gearshape")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func welcomeBranchCard(
        eyebrow: String,
        title: String,
        subtitle: String,
        systemImage: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ScholarCard(accentBorder: accent.opacity(0.45), padding: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ScholarEyebrow(text: eyebrow)
                        Spacer()
                        Image(systemName: systemImage)
                            .font(.title3)
                            .foregroundStyle(accent)
                    }
                    Text(title)
                        .font(ScholarType.sectionTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text(subtitle)
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        Text("Open \(title)")
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(accent)
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab Wrappers (iPhone)

    private var homeTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                if store.selectedTab == .zen {
                    VStack(spacing: 0) {
                        HStack {
                            Button {
                                store.selectedTab = .home
                            } label: {
                                Label("Back to Home", systemImage: "chevron.left")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(ChambersEditorialTheme.accent)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        ZenStudioView()
                    }
                } else {
                    welcomeHomeView
                }
            }
            .navigationTitle(store.selectedTab == .zen ? "Zen Studio" : "Chambers")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private var caseDeskTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                VStack(spacing: 0) {
                    if store.selectedGuidedBrief != nil || store.selectedRecord != nil {
                        caseDeskRoomBar
                    }
                    if store.selectedGuidedBrief != nil {
                        guidedBriefDetailView
                    } else if store.selectedTab == .teach {
                        teachContent
                    } else if store.selectedTab == .challenge {
                        challengeContent
                    } else {
                        caseDeskContent
                    }
                }
            }
            .navigationTitle(activeCaseTitle)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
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
        return "Case Desk"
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

    private var lsatTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                LSATStudyLabView()
            }
            .navigationTitle("LSAT Study Lab")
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
                onStartSocraticCrossExam: {
                    store.includeActiveCaseContext = true
                    store.askContextTarget = .guidedBrief(brief.id)
                    store.selectedTab = .ask
                    Task {
                        await store.sendDirectAsk(
                            "Conduct a sharp Socratic cross-examination on my brief for \(brief.document.title). Challenge the weakest link between my facts, rule, and holding—ask one focused question at a time."
                        )
                    }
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

    // MARK: - Own Words Content (Legacy Brief Fallback)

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

    // MARK: - Socratic Drill Content (Legacy Brief Cold-Call)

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
                            ScholarEyebrow(text: "Sterling's Socratic Cross-Examination")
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

    // MARK: - Ask Sterling Content (Active Case Desk Context Picker + Reuse Saved Breakdown)

    private var activeDeskDisplayTitle: String {
        if let brief = store.selectedGuidedBrief {
            return brief.document.title
        }
        if let rec = store.selectedRecord {
            return rec.sourceTitle
        }
        return "None Open"
    }

    private var askSterlingContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScholarCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            ScholarEyebrow(text: "Grounding Context")
                            Spacer()
                            ScholarPill(
                                text: store.resolvedAskContextLabel,
                                tint: ChambersEditorialTheme.accent
                            )
                        }

                        Toggle(isOn: $store.includeActiveCaseContext) {
                            Text("Ground Sterling in a case brief or saved analysis")
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                        .tint(ChambersEditorialTheme.accent)

                        if store.includeActiveCaseContext {
                            HStack {
                                Text("Source")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                Spacer()
                                Picker("Grounding Source", selection: $store.askContextTarget) {
                                    Text("Active Case Desk (\(activeDeskDisplayTitle))")
                                        .tag(AskSterlingContextTarget.activeCaseDesk)
                                    ForEach(store.guidedBriefs) { brief in
                                        Text(
                                            brief.sterlingBreakdown != nil
                                                ? "\(brief.document.title) (Saved Breakdown)"
                                                : brief.document.title
                                        )
                                        .tag(AskSterlingContextTarget.guidedBrief(brief.id))
                                    }
                                    ForEach(store.records) { rec in
                                        Text("\(rec.sourceTitle) (Archived)")
                                            .tag(AskSterlingContextTarget.legacyRecord(rec.recordId))
                                    }
                                    Text("General Legal Study (No Case)")
                                        .tag(AskSterlingContextTarget.none)
                                }
                                .pickerStyle(.menu)
                                .labelsHidden()
                                .tint(ChambersEditorialTheme.accent)
                            }

                            Text("Sterling reuses your active Case Desk brief, saved breakdown, and pinned quotes—no need to re-parse the full PDF.")
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        }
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
                                    let activePolicy = store.resolvedAskGuidedBrief?.resolvedPolicyMode
                                        ?? store.resolvedAskLegacyRecord?.resolvedPolicyMode
                                        ?? store.workspacePolicy
                                    voiceControlButtons(
                                        text: msg.text,
                                        sourceID: msg.id.uuidString,
                                        policy: activePolicy,
                                        contextLabel: store.resolvedAskContextLabel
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
                        TextField("Ask Sterling a legal, Socratic, or case question...", text: $store.directPrompt, axis: .vertical)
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
            .frame(maxWidth: 820, alignment: .leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .center)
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

    // MARK: - Open Opinions Card (Single New PDF Entry Point in Sidebar)

    private var opinionLibraryCard: some View {
        ScholarCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ScholarEyebrow(text: "Open Opinions")
                    Spacer()
                    Button {
                        store.showPDFImporter = true
                    } label: {
                        Label("New PDF", systemImage: "doc.badge.plus")
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(ChambersEditorialTheme.accent)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)
                }

                if store.guidedBriefs.isEmpty {
                    Text("Import any court opinion PDF to open it in Case Desk.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                } else {
                    ForEach(store.guidedBriefs) { brief in
                        let isSelected = store.selectedGuidedBriefId == brief.id && isInCaseDeskRooms
                        Button {
                            store.selectedGuidedBriefId = brief.id
                            store.selectedTab = .brief
                            uiState.splitVisibility = .detailOnly
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(brief.document.title)
                                        .font(ScholarType.bodyMedium)
                                        .foregroundStyle(isSelected ? ChambersEditorialTheme.accent : ChambersEditorialTheme.inkPrimary)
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

    // MARK: - Dedicated Settings View (Cleanly Separated From Sidebar Navigation)

    private var settingsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Settings & Connections")
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("Configure your theme, academic integrity policy, and optional private Sterling & Voice servers in one place.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

                settingsBlocks
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .center)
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
                ScholarEyebrow(text: "AI Inference Backend (Earl Grey)")
                Picker(
                    "Inference Backend",
                    selection: Binding(
                        get: { store.config.selectedBackend },
                        set: { newBackend in
                            store.config.selectedBackend = newBackend
                            store.saveConfig()
                        }
                    )
                ) {
                    ForEach(InferenceHostBackend.allCases) { backend in
                        Text(backend.label).tag(backend)
                    }
                }
                .pickerStyle(.menu)
                .tint(ChambersEditorialTheme.accent)

                if store.config.selectedBackend == .omen {
                    styledHostField(
                        placeholder: "HP OMEN HTTPS Host (Tailscale)",
                        text: $store.config.omenURL,
                        isURL: true
                    )
                    Text("Earl Grey routes chat, opinion breakdowns, and Socratic drills directly to your HP OMEN over Tailscale—no Mac MLX server required.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                } else {
                    styledHostField(
                        placeholder: "Custom Private HTTPS Host",
                        text: $store.config.primaryURL,
                        isURL: true
                    )
                    Text("Routes inference exclusively to your custom private HTTPS host with no automatic fallback.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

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

                    Button(store.isTestingConnection ? "Testing..." : "Test Live Generation") {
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
                        .foregroundStyle(conn.contains("Live generation verified") ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution)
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

    // Front-page empty state for Case Desk
    private var emptyCaseDeskCard: some View {
        ScrollView {
            ScholarCard {
                VStack(alignment: .leading, spacing: 14) {
                    ChambersBrandHeader(large: false)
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
                        .buttonStyle(.plain)

                        Button("Ask Sterling") {
                            store.selectedTab = .ask
                        }
                        .font(ScholarType.bodyMedium)
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}
#endif
