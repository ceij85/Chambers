import SwiftUI
import UniformTypeIdentifiers
#if canImport(PhotosUI)
import PhotosUI
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

#if os(iOS) || os(macOS)

// MARK: - Chambers Root View (iPhone, iPad, Mac)
// - Midnight-navy Liquid Glass Chambers emblem & Oxford Editorial design language
// - Clean navigation-only sidebar on iPad/Mac
// - Case Desk with Public Reporter Case Law Pull (CourtListener), PDF Reader, Own Words, & Socratic Drill
// - Ask Earl Grey Workspace with persistent multi-turn threads, multimodal attachments, & seminar prep
// - LSAT Study Lab (75-question offline bank) & Zen Studio (breathing protocols + focus timer)

private enum PublicCaseLawTab: String, CaseIterable {
    case directLookup = "Public Reporters"
    case legalBrowser = "Legal Browser"
}

private final class ChambersRootUIState: ObservableObject {
    @Published var showAdvancedSettings: Bool = false
    @Published var splitVisibility: NavigationSplitViewVisibility = .all
    @Published var tabHistory: [MobileWorkspaceTab] = []
    @Published var isNavigatingBack: Bool = false
    @Published var showImageImporter: Bool = false
    @Published var showCalendarSheet: Bool = false
    @Published var deadlineTitle: String = ""
    @Published var deadlineCategory: ChambersDeadlineCategory = .assignment
    @Published var deadlineDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @Published var deadlineLocation: String = ""
    @Published var deadlineNotes: String = ""
    @Published var deadlineReminderMinutes: Int = 60
    @Published var caseLawQuery: String = ""
    @Published var caseLawTab: PublicCaseLawTab = .directLookup
    #if canImport(PhotosUI)
    @Published var selectedPhotoItem: PhotosPickerItem? = nil
    #endif
}

public struct CharlesProAppleRootView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var voice: SterlingVoiceClient
    @StateObject private var uiState = ChambersRootUIState()
    @StateObject private var voiceService = EarlGreyVoiceService()
    @StateObject private var calendarService = ChambersCalendarService()
    #if canImport(WebKit)
    @StateObject private var browserModel = PublicLegalBrowserModel()
    #endif

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    public init(store: CharlesProMobileStore) {
        self.store = store
        self.voice = store.voice
    }

    private var themeAccent: Color { store.backdropStyle.themeAccent }

    private func navigateBack() {
        chambersDismissKeyboard()
        if store.selectedTab == .challenge {
            store.selectedTab = .teach
            return
        }
        if store.selectedTab == .teach {
            store.selectedTab = .brief
            return
        }
        uiState.isNavigatingBack = true
        if let previous = uiState.tabHistory.popLast() {
            withAnimation(.easeInOut(duration: 0.22)) {
                store.selectedTab = previous
            }
        } else if store.selectedTab != .home {
            withAnimation(.easeInOut(duration: 0.22)) {
                store.selectedTab = .home
            }
        } else {
            withAnimation(.easeInOut(duration: 0.22)) {
                uiState.splitVisibility = .all
            }
        }
    }

    private var leftEdgeSwipeBackGesture: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .local)
            .onEnded { value in
                guard value.startLocation.x < 48,
                      value.translation.width > 72,
                      abs(value.translation.height) < 60 else { return }
                navigateBack()
            }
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
        .environment(\.chambersBackdropStyle, store.backdropStyle)
        .tint(themeAccent)
        .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        .chambersKeyboardDismissToolbar()
        .onChange(of: store.selectedTab) { oldTab, newTab in
            guard oldTab != newTab else { return }
            if uiState.isNavigatingBack {
                uiState.isNavigatingBack = false
            } else {
                if uiState.tabHistory.last != oldTab {
                    uiState.tabHistory.append(oldTab)
                    if uiState.tabHistory.count > 16 {
                        uiState.tabHistory.removeFirst()
                    }
                }
            }
        }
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
        .fileImporter(
            isPresented: $uiState.showImageImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                let didAccess = first.startAccessingSecurityScopedResource()
                defer { if didAccess { first.stopAccessingSecurityScopedResource() } }
                if let raw = try? Data(contentsOf: first) {
                    let jpeg = Self.compressedJPEGData(from: raw) ?? raw
                    store.attachImage(jpeg, label: first.lastPathComponent)
                }
            }
        }
        #if canImport(PhotosUI)
        .onChange(of: uiState.selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let raw = try? await newItem.loadTransferable(type: Data.self) {
                    let jpeg = Self.compressedJPEGData(from: raw) ?? raw
                    await MainActor.run {
                        store.attachImage(jpeg, label: "Schedule / Photo")
                        uiState.selectedPhotoItem = nil
                    }
                }
            }
        }
        #endif
        .sheet(isPresented: $store.showCaseLawSearchSheet) {
            publicCaseLawSheet
                .environment(\.chambersBackdropStyle, store.backdropStyle)
                .tint(themeAccent)
                .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        }
        .sheet(isPresented: $uiState.showCalendarSheet) {
            calendarDeadlinesSheet
                .environment(\.chambersBackdropStyle, store.backdropStyle)
                .tint(themeAccent)
                .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        }
        .sheet(
            isPresented: Binding(
                get: { store.pendingScheduleReviewCourses != nil },
                set: { isPresented in
                    if !isPresented { store.pendingScheduleReviewCourses = nil }
                }
            )
        ) {
            scheduleReviewSheet
                .environment(\.chambersBackdropStyle, store.backdropStyle)
                .tint(themeAccent)
                .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        }
    }

    // MARK: - iPhone Layout (5 Clean Tabs: Home, Case Desk, Ask Earl Grey, LSAT Lab, Settings)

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
        .tint(themeAccent)
    }

    // MARK: - iPad / Mac / Duo Split Layout (Responsive & Centered Across All Window States)

    private var isInCaseDeskRooms: Bool {
        store.selectedTab == .brief || store.selectedTab == .teach || store.selectedTab == .challenge
    }

    private var iPadSplitLayout: some View {
        NavigationSplitView(columnVisibility: $uiState.splitVisibility) {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                navigationSidebar
            }
            .navigationSplitViewColumnWidth(min: 245, ideal: 270, max: 310)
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
                        LSATStudyLabView(store: store)
                    case .zen:
                        ZenStudioView()
                    case .desk:
                        settingsContent
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(leftEdgeSwipeBackGesture)
            .toolbar {
                if !uiState.tabHistory.isEmpty || store.selectedTab != .home {
                    ToolbarItem(placement: .navigation) {
                        Button {
                            navigateBack()
                        } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                        .foregroundStyle(themeAccent)
                    }
                }
                if isInCaseDeskRooms && store.selectedRecord != nil && store.selectedGuidedBrief == nil {
                    ToolbarItem(placement: .automatic) {
                        Button("Copy Brief") { store.copySelectedAnalysisForPages() }
                            .foregroundStyle(themeAccent)
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .tint(themeAccent)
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
                                        .foregroundStyle(isSelected ? themeAccent : ChambersEditorialTheme.inkSecondary)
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
                                        .fill(isSelected ? themeAccent.opacity(0.16) : Color.clear)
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
        .chambersInteractiveScroll()
    }

    // MARK: - Centered Commercial Home Workspace

    private var welcomeHomeView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    ChambersBrandHeader(large: true)
                    Text("A calm, scholarly study desk for court opinions, seminar preparation with Earl Grey, LSAT drills, and deep focus.")
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(4)
                        .frame(maxWidth: 700, alignment: .leading)
                }
                .padding(.top, 8)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 300, maximum: 540), spacing: 16)],
                    spacing: 16
                ) {
                    welcomeBranchCard(
                        eyebrow: "Case Briefing",
                        title: "Case Desk",
                        subtitle: store.guidedBriefs.isEmpty
                            ? "Pull public opinions or import PDFs to read, pin verbatim quotes, brief step by step, and review with Earl Grey."
                            : "\(store.guidedBriefs.count) open \(store.guidedBriefs.count == 1 ? "opinion" : "opinions") ready for reading, seminar prep, and Socratic drill.",
                        systemImage: "doc.text.magnifyingglass",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .brief
                        if store.selectedGuidedBrief != nil {
                            uiState.splitVisibility = .detailOnly
                        }
                    }

                    welcomeBranchCard(
                        eyebrow: "Academic Companion",
                        title: "Ask Earl Grey",
                        subtitle: "Discuss \(store.resolvedAskContextLabel), prepare to speak knowledgeably in class, or attach screenshots and readings.",
                        systemImage: "bubble.left.and.text.bubble.right",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .ask
                    }

                    welcomeBranchCard(
                        eyebrow: "Adaptive Practice & Drills",
                        title: "LSAT Study Lab",
                        subtitle: "75 Logical Reasoning & Reading Comprehension drills plus dynamic practice generation and mastery tracking.",
                        systemImage: "graduationcap",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .lsat
                    }

                    welcomeBranchCard(
                        eyebrow: "Breathing & Deep Work",
                        title: "Zen Studio",
                        subtitle: "Guided breathing protocols paired with a natural-language focus studio to start cleanly and close the loop.",
                        systemImage: "leaf",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .zen
                    }
                }

                if !store.savedScheduleCourses.isEmpty {
                    ScholarCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ScholarEyebrow(text: "Academic Schedule")
                                Spacer()
                                Text("\(store.savedScheduleCourses.count) \(store.savedScheduleCourses.count == 1 ? "Course" : "Courses")")
                                    .font(ScholarType.mono)
                                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                            }
                            ForEach(store.savedScheduleCourses) { course in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(course.courseCode.isEmpty ? course.courseName : "\(course.courseCode) · \(course.courseName)")
                                        .font(ScholarType.bodyMedium)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    Spacer()
                                    Text([course.days, course.startTime, course.location].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                        .multilineTextAlignment(.trailing)
                                }
                            }
                        }
                    }
                }

                ScholarCard(padding: 14) {
                    ChambersGlassContainer(spacing: 10) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                newOpinionPDFButton
                                pullPublicCaseButton
                                calendarButton
                                Spacer()
                                settingsGearButton
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    newOpinionPDFButton
                                    pullPublicCaseButton
                                }
                                HStack(spacing: 12) {
                                    calendarButton
                                    Spacer()
                                    settingsGearButton
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 1120, alignment: .leading)
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
    }

    private var newOpinionPDFButton: some View {
        Button {
            store.showPDFImporter = true
        } label: {
            Label("New Opinion PDF", systemImage: "doc.badge.plus")
                .font(ScholarType.bodyMedium)
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private var pullPublicCaseButton: some View {
        Button {
            store.showCaseLawSearchSheet = true
        } label: {
            Label("Pull Public Case", systemImage: "building.columns")
                .font(ScholarType.bodyMedium)
                .foregroundStyle(themeAccent)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private var calendarButton: some View {
        Button {
            calendarService.refreshAuthorizationState()
            uiState.showCalendarSheet = true
        } label: {
            Label("Calendar", systemImage: "calendar.badge.plus")
                .font(ScholarType.subhead)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .chambersGlassAction()
        }
        .buttonStyle(.plain)
    }

    private var settingsGearButton: some View {
        Button {
            store.selectedTab = .desk
        } label: {
            Label("Settings", systemImage: "gearshape")
                .font(ScholarType.subhead)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .chambersGlassAction()
        }
        .buttonStyle(.plain)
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
            ScholarCard(accentBorder: accent.opacity(0.32), padding: 18) {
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
                .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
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
                                navigateBack()
                            } label: {
                                Label("Back", systemImage: "chevron.left")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(themeAccent)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        ZenStudioView()
                    }
                    .contentShape(Rectangle())
                    .simultaneousGesture(leftEdgeSwipeBackGesture)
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
                ToolbarItemGroup(placement: .automatic) {
                    Button {
                        store.showCaseLawSearchSheet = true
                    } label: {
                        Label("Pull Public Case", systemImage: "building.columns")
                    }
                    .foregroundStyle(ChambersEditorialTheme.accent)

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
            .navigationTitle("Ask Earl Grey")
        }
    }

    private var lsatTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                LSATStudyLabView(store: store)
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
        .chambersInteractiveScroll()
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
        .chambersInteractiveScroll()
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
                            ScholarEyebrow(text: "Earl Grey's Socratic Cross-Examination")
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
                            ScholarEyebrow(text: "Earl Grey's Critique")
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
        VStack(spacing: 12) {
            ScholarCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ScholarEyebrow(text: "Earl Grey's Workspace")
                        Spacer()
                        if !store.conversations.isEmpty {
                            Menu {
                                ForEach(store.conversations) { thread in
                                    Button {
                                        store.selectConversation(thread.id)
                                    } label: {
                                        if thread.id == store.activeConversationId {
                                            Label(thread.title, systemImage: "checkmark")
                                        } else {
                                            Text(thread.title)
                                        }
                                    }
                                }
                            } label: {
                                Label("Conversations (\(store.conversations.count))", systemImage: "clock.arrow.circlepath")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(themeAccent)
                            }
                        }
                        Button {
                            chambersDismissKeyboard()
                            store.startNewConversation()
                        } label: {
                            Label("New Chat", systemImage: "square.and.pencil")
                                .font(ScholarType.caption.weight(.semibold))
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        ScholarEyebrow(text: "Grounding Context")
                            .fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 6)
                        Text(store.resolvedAskContextLabel)
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(themeAccent)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(themeAccent.opacity(0.14)))
                    }

                    Toggle(isOn: $store.includeActiveCaseContext) {
                        Text("Ground Earl Grey in a case brief or saved analysis")
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }
                    .tint(themeAccent)

                    if store.includeActiveCaseContext {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Source")
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                            Menu {
                                Button {
                                    store.askContextTarget = .activeCaseDesk
                                } label: {
                                    Text("Active Case Desk (\(activeDeskDisplayTitle))")
                                }
                                ForEach(store.guidedBriefs) { brief in
                                    Button {
                                        store.askContextTarget = .guidedBrief(brief.id)
                                    } label: {
                                        Text(
                                            brief.sterlingBreakdown != nil
                                                ? "\(brief.document.title) (Saved Analysis)"
                                                : brief.document.title
                                        )
                                    }
                                }
                                ForEach(store.records) { rec in
                                    Button {
                                        store.askContextTarget = .legacyRecord(rec.recordId)
                                    } label: {
                                        Text("\(rec.sourceTitle) (Archived)")
                                    }
                                }
                                Button {
                                    store.askContextTarget = .none
                                } label: {
                                    Text("General Legal Study (No Case)")
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(store.resolvedAskContextLabel)
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(themeAccent)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer()
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(themeAccent)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .frame(maxWidth: .infinity, alignment: .leading)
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

                        if store.resolvedAskGuidedBrief != nil || store.resolvedAskLegacyRecord != nil {
                            ScrollView(.horizontal, showsIndicators: false) {
                                ChambersGlassContainer(spacing: 8) {
                                    HStack(spacing: 8) {
                                        seminarPrepChip("Explain in Plain English") {
                                            "Explain \(store.resolvedAskContextLabel) in clear, plain English for a first-year law student: what happened, what the court decided, and why it matters."
                                        }
                                        seminarPrepChip("Speak Knowledgeably in Class") {
                                            "Help me speak knowledgeably about \(store.resolvedAskContextLabel) in seminar. Give me the core rule, key factual anchors, and how to articulate the court's reasoning naturally."
                                        }
                                        seminarPrepChip("Cold-Call Prep") {
                                            "What are the 2 hardest cold-call questions a professor might ask about \(store.resolvedAskContextLabel), and how should I answer them?"
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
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
                    if let schedStatus = store.scheduleStatus {
                        ScholarCard(accentBorder: ChambersEditorialTheme.verified, padding: 12) {
                            Text(schedStatus)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.verified)
                        }
                    }

                    if store.directMessages.isEmpty {
                        ScholarCard(padding: 18) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Ready to explore \(store.resolvedAskContextLabel)")
                                    .font(ScholarType.cardHeading)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                Text("Ask Earl Grey to break down a rule in plain language, stress-test a cold-call answer, summarize doctrinal tension, or parse an uploaded reading schedule screenshot.")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                    .lineSpacing(3)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        ForEach(store.directMessages) { msg in
                            ScholarCard(accentBorder: msg.isUser ? nil : themeAccent.opacity(0.45)) {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        ScholarEyebrow(text: msg.isUser ? "You" : "Earl Grey")
                                        if let att = msg.attachmentLabel {
                                            ScholarPill(text: att, tint: ChambersEditorialTheme.inkSecondary)
                                        }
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
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .chambersInteractiveScroll()
            .frame(maxHeight: .infinity)

            ScholarCard(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    if let label = store.pendingAttachmentLabel {
                        HStack(spacing: 8) {
                            Image(systemName: "photo")
                                .foregroundStyle(themeAccent)
                            Text(label)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineLimit(1)
                            Spacer()
                            Button {
                                Task { await store.extractScheduleFromAttachedImage() }
                            } label: {
                                Text(store.isExtractingSchedule ? "Extracting..." : "Extract Schedule")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(themeAccent)
                            }
                            .disabled(store.isExtractingSchedule)

                            Button {
                                store.clearAttachedImage()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ChambersEditorialTheme.paperSubtle))
                    }

                    TextField("Ask Earl Grey about a case, concept, or attached screenshot...", text: $store.directPrompt, axis: .vertical)
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(2...5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(ChambersEditorialTheme.notesCanvasFill)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.75)
                                )
                        )

                    ChambersGlassContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            #if canImport(PhotosUI)
                            PhotosPicker(selection: $uiState.selectedPhotoItem, matching: .images) {
                                Label("Photo", systemImage: "photo.badge.plus")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(themeAccent)
                            }
                            .buttonStyle(.plain)
                            #endif

                            Button {
                                uiState.showImageImporter = true
                            } label: {
                                Label("File", systemImage: "paperclip")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            }
                            .buttonStyle(.plain)

                            Text(voice.state.isActive ? voice.state.label : store.statusMessage)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                .lineLimit(1)

                            Spacer()

                            Button {
                                chambersDismissKeyboard()
                                Task { await store.sendDirectAsk() }
                            } label: {
                                Text(store.isBusy ? "Sending..." : "Ask Earl Grey")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .chambersGlassAction(prominent: true, tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isBusy || store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 1040, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    @ViewBuilder
    private func seminarPrepChip(_ label: String, buildPrompt: @escaping () -> String) -> some View {
        Button {
            chambersDismissKeyboard()
            let prompt = buildPrompt()
            Task { await store.sendDirectAsk(prompt) }
        } label: {
            Text(label)
                .font(ScholarType.caption.weight(.medium))
                .foregroundStyle(themeAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .chambersGlassAction(tint: themeAccent)
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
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
                HStack(spacing: 10) {
                    ScholarEyebrow(text: "Open Opinions")
                    Spacer()
                    Button {
                        store.showCaseLawSearchSheet = true
                    } label: {
                        Label("Pull", systemImage: "building.columns")
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.plain)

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
                    Text("Configure your theme, academic integrity policy, and private Earl Grey & Voice servers.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

                settingsBlocks
            }
            .frame(maxWidth: 960, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
    }

    @ViewBuilder
    private var settingsBlocks: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Appearance & Paper Surface")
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
                .tint(themeAccent)
                Text(store.backdropStyle.descriptionText)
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
                ScholarEyebrow(text: "AI Assistant Server (Earl Grey)")
                Picker(
                    "AI Server",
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
                        placeholder: "Primary Server URL (HTTPS)",
                        text: $store.config.omenURL,
                        isURL: true
                    )
                } else {
                    styledHostField(
                        placeholder: "Secondary Server URL (HTTPS)",
                        text: $store.config.primaryURL,
                        isURL: true
                    )
                }

                SecureField("Access Token (API key or bearer token)", text: $store.config.bearerToken)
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
                ScholarEyebrow(text: "Earl Grey's Voice")
                styledHostField(
                    placeholder: "Primary Voice Server URL (Optional)",
                    text: $voice.config.primaryVoiceURL,
                    isURL: true
                )
                styledHostField(
                    placeholder: "Backup Voice Server URL (Optional)",
                    text: $voice.config.fallbackVoiceURL,
                    isURL: true
                )
                SecureField("Voice Access Token (Optional)", text: $voice.config.voiceToken)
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

                    Button(voice.isTestingConnection ? "Testing..." : "Test Voice Server") {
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

                DisclosureGroup("Offline Device Voice (Apple Speech)") {
                    EarlGreyVoiceSettingsSection(voiceService: voiceService)
                        .padding(.top, 6)
                }
                .font(ScholarType.caption)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                .tint(ChambersEditorialTheme.accent)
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
            ScholarCard(padding: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    ChambersBrandHeader(large: false)
                    Text("Open a new court opinion.")
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("Pull a decision from public reporters or import any opinion PDF to annotate, brief step by step, and prepare to speak knowledgeably with Earl Grey.")
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)

                    ChambersGlassContainer(spacing: 12) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) {
                                newOpinionPDFButton
                                pullPublicCaseButton
                                Button("Ask Earl Grey") {
                                    store.selectedTab = .ask
                                }
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .chambersGlassAction()
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    newOpinionPDFButton
                                    pullPublicCaseButton
                                }
                                Button("Ask Earl Grey") {
                                    store.selectedTab = .ask
                                }
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .chambersGlassAction()
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
    }

    // MARK: - Zero-Key Public Case Law & Built-in Legal Reader Sheet

    private var publicCaseLawSheet: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                VStack(spacing: 10) {
                    Picker("Case Law Mode", selection: $uiState.caseLawTab) {
                        ForEach(PublicCaseLawTab.allCases, id: \.self) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if uiState.caseLawTab == .directLookup {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                ScholarCard(padding: 14) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        ScholarEyebrow(text: "Free Public Reporters (No Account Needed)")
                                        Text("Pull cases directly from Harvard's unrestricted Case.law archive by citation (e.g. 248 N.Y. 339, 347 U.S. 483) or search Library of Congress U.S. Reports by case name.")
                                            .font(ScholarType.caption)
                                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                                        HStack(spacing: 10) {
                                            TextField("Citation or U.S. Supreme Court case name...", text: $uiState.caseLawQuery)
                                                .font(ScholarType.body)
                                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                                .onSubmit {
                                                    Task { await store.searchPublicCaseLaw(query: uiState.caseLawQuery) }
                                                }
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

                                             Button {
                                                chambersDismissKeyboard()
                                                Task { await store.searchPublicCaseLaw(query: uiState.caseLawQuery) }
                                            } label: {
                                                Text(store.isSearchingCaseLaw ? "Searching..." : "Search")
                                                    .font(ScholarType.bodyMedium)
                                                    .foregroundStyle(Color.white)
                                                    .padding(.horizontal, 16)
                                                    .padding(.vertical, 9)
                                                    .chambersGlassAction(prominent: true, tint: themeAccent)
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(store.isSearchingCaseLaw || store.isImportingCaseLaw)
                                        }

                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 8) {
                                                quickCitationChip("248 N.Y. 339")
                                                quickCitationChip("347 U.S. 483")
                                                quickCitationChip("Marbury v. Madison")
                                                quickCitationChip("384 U.S. 436")
                                            }
                                        }
                                    }
                                }

                                if let err = store.caseLawError {
                                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                                        Text(err)
                                            .font(ScholarType.caption)
                                            .foregroundStyle(ChambersEditorialTheme.caution)
                                    }
                                } else if let status = store.caseLawStatus {
                                    Text(status)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                        .padding(.horizontal, 4)
                                }

                                ForEach(store.caseLawSearchResults) { item in
                                    ScholarCard(padding: 14) {
                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack {
                                                Text(item.caseName)
                                                    .font(ScholarType.cardHeading)
                                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                                Spacer()
                                                ScholarPill(text: item.source.rawValue, tint: ChambersEditorialTheme.inkSecondary)
                                            }

                                            let meta = [item.citation, item.court, item.dateFiled]
                                                .filter { !$0.isEmpty }
                                                .joined(separator: " · ")
                                            if !meta.isEmpty {
                                                Text(meta)
                                                    .font(ScholarType.mono)
                                                    .foregroundStyle(ChambersEditorialTheme.accent)
                                            }

                                            if !item.summary.isEmpty {
                                                Text(item.summary)
                                                    .font(ScholarType.caption)
                                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                                    .lineLimit(3)
                                            }

                                            HStack {
                                                if let url = URL(string: item.sourceURL) {
                                                    Link("Source", destination: url)
                                                        .font(ScholarType.caption)
                                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                                }
                                                Spacer()
                                                Button {
                                                    Task {
                                                        if await store.importPublicCaseLawResult(item) != nil {
                                                            store.showCaseLawSearchSheet = false
                                                            store.selectedTab = .brief
                                                            uiState.splitVisibility = .detailOnly
                                                        }
                                                    }
                                                } label: {
                                                    Text(store.isImportingCaseLaw ? "Importing..." : "Import to Case Desk")
                                                        .font(ScholarType.caption.weight(.semibold))
                                                        .foregroundStyle(Color.white)
                                                        .padding(.horizontal, 12)
                                                        .padding(.vertical, 6)
                                                        .background(Capsule().fill(ChambersEditorialTheme.accent))
                                                }
                                                .disabled(store.isImportingCaseLaw)
                                            }
                                            .padding(.top, 2)
                                        }
                                    }
                                }
                            }
                            .padding(16)
                        }
                        .chambersInteractiveScroll()
                    } else {
                        #if canImport(WebKit)
                        PublicLegalBrowserContainerView(
                            model: browserModel,
                            onImportPDFData: { pdfData, title, sourceURL in
                                if store.importCapturedWebOpinionPDF(pdfData, title: title, sourceURL: sourceURL) != nil {
                                    store.showCaseLawSearchSheet = false
                                    store.selectedTab = .brief
                                    uiState.splitVisibility = .detailOnly
                                }
                            },
                            onError: { message in
                                store.caseLawError = message
                                browserModel.statusMessage = message
                            }
                        )
                        #else
                        ContentUnavailableView("Web Reader Unavailable", systemImage: "safari")
                        #endif
                    }
                }
            }
            .navigationTitle("Public Case Law")
            .chambersKeyboardDismissToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { store.showCaseLawSearchSheet = false }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 580)
        #endif
    }

    @ViewBuilder
    private func quickCitationChip(_ query: String) -> some View {
        Button {
            uiState.caseLawQuery = query
            Task { await store.searchPublicCaseLaw(query: query) }
        } label: {
            Text(query)
                .font(ScholarType.mono)
                .foregroundStyle(ChambersEditorialTheme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(ChambersEditorialTheme.notesCanvasFill)
                        .overlay(Capsule().strokeBorder(ChambersEditorialTheme.accent.opacity(0.45), lineWidth: 1))
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Editable Academic Schedule Review Sheet

    private var scheduleReviewSheet: some View {
        let coursesBinding = Binding<[AcademicScheduleCourse]>(
            get: { store.pendingScheduleReviewCourses ?? [] },
            set: { store.pendingScheduleReviewCourses = $0 }
        )
        return NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Review and edit the extracted schedule below before saving. Unclear fields were left blank—never guessed.")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                        ForEach(coursesBinding) { $course in
                            ScholarCard(padding: 12) {
                                VStack(alignment: .leading, spacing: 8) {
                                    TextField("Course Name", text: $course.courseName)
                                        .font(ScholarType.bodyMedium)
                                    HStack(spacing: 8) {
                                        TextField("Code", text: $course.courseCode)
                                            .font(ScholarType.mono)
                                        TextField("Days", text: $course.days)
                                            .font(ScholarType.caption)
                                    }
                                    HStack(spacing: 8) {
                                        TextField("Start", text: $course.startTime)
                                            .font(ScholarType.caption)
                                        TextField("End", text: $course.endTime)
                                            .font(ScholarType.caption)
                                    }
                                    HStack(spacing: 8) {
                                        TextField("Location", text: $course.location)
                                            .font(ScholarType.caption)
                                        TextField("Format", text: $course.deliveryFormat)
                                            .font(ScholarType.caption)
                                    }
                                    if !course.uncertaintyNote.isEmpty {
                                        Text("Check: \(course.uncertaintyNote)")
                                            .font(ScholarType.caption)
                                            .foregroundStyle(ChambersEditorialTheme.caution)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .chambersInteractiveScroll()
            }
            .navigationTitle("Review Schedule")
            .chambersKeyboardDismissToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { store.pendingScheduleReviewCourses = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Approve & Save") {
                        store.saveApprovedSchedule(coursesBinding.wrappedValue)
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 480)
        #endif
    }

    // MARK: - Native Apple Calendar & Legal Deadlines Sheet

    private var calendarDeadlinesSheet: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ScholarCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                ScholarEyebrow(text: "Add to Apple Calendar")
                                Text("Save LSAT/Bar exam dates, class assignments, or hearings directly into Apple Calendar so you get one unified reminder without duplicate notifications.")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                                Picker("Category", selection: $uiState.deadlineCategory) {
                                    ForEach(ChambersDeadlineCategory.allCases) { cat in
                                        Text(cat.rawValue).tag(cat)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(ChambersEditorialTheme.accent)

                                TextField("Title (e.g., LSAT Exam, Torts Brief Due, Oral Argument)", text: $uiState.deadlineTitle)
                                    .font(ScholarType.body)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                                DatePicker("Date & Time", selection: $uiState.deadlineDate)
                                    .font(ScholarType.subhead)
                                    .tint(ChambersEditorialTheme.accent)

                                TextField("Location / Room (optional)", text: $uiState.deadlineLocation)
                                    .font(ScholarType.caption)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                                TextField("Notes (optional)", text: $uiState.deadlineNotes, axis: .vertical)
                                    .font(ScholarType.caption)
                                    .lineLimit(2...4)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                                Picker("Alert", selection: $uiState.deadlineReminderMinutes) {
                                    Text("No Alert").tag(0)
                                    Text("30 min before").tag(30)
                                    Text("1 hour before").tag(60)
                                    Text("1 day before").tag(1440)
                                }
                                .pickerStyle(.menu)
                                .tint(ChambersEditorialTheme.inkSecondary)

                                 Button {
                                    chambersDismissKeyboard()
                                    Task {
                                        let reminder = uiState.deadlineReminderMinutes > 0 ? uiState.deadlineReminderMinutes : nil
                                        let saved = await calendarService.saveDeadlineToAppleCalendar(
                                            title: uiState.deadlineTitle,
                                            category: uiState.deadlineCategory,
                                            startDate: uiState.deadlineDate,
                                            location: uiState.deadlineLocation,
                                            notes: uiState.deadlineNotes,
                                            reminderMinutesBefore: reminder
                                        )
                                        if saved {
                                            uiState.deadlineTitle = ""
                                            uiState.deadlineLocation = ""
                                            uiState.deadlineNotes = ""
                                        }
                                    }
                                } label: {
                                    Label("Save to Apple Calendar", systemImage: "calendar.badge.plus")
                                        .font(ScholarType.bodyMedium)
                                        .foregroundStyle(Color.white)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .chambersGlassAction(prominent: true, tint: themeAccent)
                                }
                                .buttonStyle(.plain)

                                if let status = calendarService.statusMessage {
                                    Text(status)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.verified)
                                }
                                if let err = calendarService.errorMessage {
                                    Text(err)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.caution)
                                }
                            }
                        }

                        if !calendarService.upcomingEvents.isEmpty {
                            ScholarCard(padding: 14) {
                                VStack(alignment: .leading, spacing: 8) {
                                    ScholarEyebrow(text: "Upcoming in Apple Calendar")
                                    ForEach(calendarService.upcomingEvents) { ev in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(ev.title)
                                                .font(ScholarType.subhead)
                                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                            Text(ev.startDate.formatted(date: .abbreviated, time: .shortened))
                                                .font(ScholarType.caption)
                                                .foregroundStyle(ChambersEditorialTheme.accent)
                                        }
                                        .padding(.vertical, 3)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .chambersInteractiveScroll()
            }
            .navigationTitle("Calendar & Deadlines")
            .chambersKeyboardDismissToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { uiState.showCalendarSheet = false }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 520)
        #endif
    }

    private static func compressedJPEGData(from rawData: Data) -> Data? {
        #if canImport(UIKit)
        guard let image = UIImage(data: rawData) else { return nil }
        return image.jpegData(compressionQuality: 0.85)
        #elseif canImport(AppKit)
        guard let image = NSImage(data: rawData),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
        #else
        return rawData
        #endif
    }
}
#endif
