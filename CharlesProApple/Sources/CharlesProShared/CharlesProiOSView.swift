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

private enum CourtFormsSourceTab: String, CaseIterable {
    case catalog = "Illinois Archive"
    case webBrowser = "Web / Federal"
}

private final class ChambersRootUIState: ObservableObject {
    @Published var showAdvancedSettings: Bool = false
    @Published var splitVisibility: NavigationSplitViewVisibility = .all
    @Published var tabHistory: [MobileWorkspaceTab] = []
    @Published var isNavigatingBack: Bool = false
    @Published var showImageImporter: Bool = false
    @Published var caseLawQuery: String = ""
    @Published var caseLawTab: PublicCaseLawTab = .directLookup
    @Published var courtFormsTab: CourtFormsSourceTab = .catalog
    #if canImport(PhotosUI)
    @Published var selectedPhotoItem: PhotosPickerItem? = nil
    #endif
}

public struct CharlesProAppleRootView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var voice: SterlingVoiceClient
    @StateObject private var uiState = ChambersRootUIState()
    @StateObject private var voiceService = EarlGreyVoiceService()
    #if canImport(WebKit)
    @StateObject private var browserModel = PublicLegalBrowserModel()
    @StateObject private var formsBrowserModel = PublicLegalBrowserModel(
        initialURLString: "https://www.uscourts.gov/forms-rules/forms",
        initialTitle: "Federal Court Forms"
    )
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
        .task(id: store.config.activeInferenceTarget?.url) {
            await store.refreshAvailableModels()
        }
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
            isPresented: $store.showCourtFormFileImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                do {
                    _ = try store.courtFormsStore.importFormPDF(from: first)
                    store.selectedTab = .forms
                    uiState.splitVisibility = .detailOnly
                } catch {
                    store.courtFormsStore.errorMessage = error.localizedDescription
                }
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
            allowedContentTypes: [.image, .pdf, .plainText, .rtf,
                                  UTType(filenameExtension: "docx") ?? .data,
                                  UTType(filenameExtension: "doc") ?? .data,
                                  UTType(filenameExtension: "md") ?? .plainText],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                if ["pdf", "txt", "md", "doc", "docx", "rtf"].contains(first.pathExtension.lowercased()) {
                    Task { await store.uploadDocument(from: first) }
                    return
                }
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
        .sheet(isPresented: $store.showCourtFormSearchSheet) {
            courtFormsSheet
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
                case .brief, .teach, .challenge, .forms, .ethics: return .brief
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
                    case .forms:
                        CourtFormsPracticeView(store: store)
                    case .ethics:
                        EthicsRulesWorkspaceView(store: store)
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
        let selectionBinding = Binding<MobileWorkspaceTab>(
            get: { store.selectedTab == .challenge ? .challenge : .brief },
            set: { store.selectedTab = $0 }
        )
        return Picker("Case Desk Room", selection: selectionBinding) {
            Text("Brief").tag(MobileWorkspaceTab.brief)
            Text("Socratic Drill").tag(MobileWorkspaceTab.challenge)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var activeGuidedRoom: GuidedBriefWorkspaceView.GuidedWorkspaceRoom {
        switch store.selectedTab {
        case .challenge: return .challenge
        default: return .brief
        }
    }

    // MARK: - Clean Navigation-Only Sidebar (Zero Settings Clutter, Single New PDF Action)

    private var sidebarDestinations: [MobileWorkspaceTab] {
        [.home, .brief, .forms, .ethics, .ask, .lsat, .zen, .desk]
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
                        eyebrow: "Official Filings & Forms",
                        title: "Court Forms",
                        subtitle: store.courtFormsStore.forms.isEmpty
                            ? "Search the Illinois court forms archive or pull Federal forms, complete fillable fields cleanly, export unmarked PDFs, and discuss procedure with Earl Grey."
                            : "\(store.courtFormsStore.forms.count) court \(store.courtFormsStore.forms.count == 1 ? "form" : "forms") ready to read, complete, and export cleanly.",
                        systemImage: "doc.plaintext",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .forms
                        if store.courtFormsStore.selectedForm != nil {
                            uiState.splitVisibility = .detailOnly
                        }
                    }

                    welcomeBranchCard(
                        eyebrow: "ABA & Illinois ARDC",
                        title: "ABA & ARDC Rules",
                        subtitle: store.ethicsRulesStore.hasUpdatesAvailable
                            ? "Updates detected on live ABA or ARDC portals. Search Model Rules, Illinois Article VIII, and disciplinary standards by keyword."
                            : "Keyword search across all ABA Model Rules, Illinois Article VIII, ARDC Rules, and Rule 711 with live update verification.",
                        systemImage: "text.book.closed",
                        accent: themeAccent
                    ) {
                        store.selectedTab = .ethics
                        uiState.splitVisibility = .detailOnly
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
                                    .font(ScholarType.caption.monospacedDigit())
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
                                pullCourtFormButton
                                Spacer()
                                settingsGearButton
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    newOpinionPDFButton
                                    pullPublicCaseButton
                                    pullCourtFormButton
                                }
                                settingsGearButton
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    newOpinionPDFButton
                                    pullPublicCaseButton
                                }
                                HStack(spacing: 10) {
                                    pullCourtFormButton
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
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private var pullCourtFormButton: some View {
        Button {
            store.showCourtFormSearchSheet = true
        } label: {
            Label("Pull Court Form", systemImage: "doc.plaintext")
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
            ScholarCard(accentBorder: accent.opacity(0.32), padding: 18, interactive: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ScholarEyebrow(text: eyebrow)
                        Spacer()
                        Image(systemName: systemImage)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(accent)
                            .frame(width: 34, height: 34)
                            .chambersGlassAction(tint: accent)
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
                    HStack(spacing: 5) {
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
                    if store.selectedTab != .forms && store.selectedTab != .ethics,
                       (store.selectedGuidedBrief != nil || store.selectedRecord != nil) {
                        caseDeskRoomBar
                    }
                    if store.selectedTab == .forms {
                        CourtFormsPracticeView(store: store)
                    } else if store.selectedTab == .ethics {
                        EthicsRulesWorkspaceView(store: store)
                    } else if store.selectedGuidedBrief != nil {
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
                    Menu {
                        Button {
                            store.showCaseLawSearchSheet = true
                        } label: {
                            Label("Pull Public Case", systemImage: "building.columns")
                        }
                        Button {
                            store.showCourtFormSearchSheet = true
                        } label: {
                            Label("Pull Court Form", systemImage: "doc.plaintext")
                        }
                        Button {
                            store.showPDFImporter = true
                        } label: {
                            Label("New Opinion PDF", systemImage: "doc.badge.plus")
                        }
                        Button {
                            store.showCourtFormFileImporter = true
                        } label: {
                            Label("Import Form PDF", systemImage: "square.and.arrow.down")
                        }
                        Divider()
                        Button {
                            store.selectedTab = .brief
                        } label: {
                            Label("Switch to Case Desk", systemImage: "doc.text.magnifyingglass")
                        }
                        Button {
                            store.selectedTab = .forms
                        } label: {
                            Label("Switch to Court Forms", systemImage: "doc.plaintext")
                        }
                        Button {
                            store.selectedTab = .ethics
                        } label: {
                            Label("Switch to ABA & ARDC Rules", systemImage: "text.book.closed")
                        }
                    } label: {
                        Image(systemName: "plus")
                    }
                    .foregroundStyle(themeAccent)
                }
            }
        }
    }

    private var activeCaseTitle: String {
        if store.selectedTab == .forms {
            return store.courtFormsStore.selectedForm?.title ?? "Court Forms"
        }
        if store.selectedTab == .ethics {
            return "ABA & ARDC Rules"
        }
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
                isGeneratingSocratic: store.isGeneratingCaseSocratic,
                evaluatingSocraticId: store.evaluatingCaseSocraticId,
                socraticErrorMessage: store.caseSocraticError,
                isVoiceAvailable: voice.hasConfiguredVoiceHost,
                isVoiceActive: voice.state.isActive && voice.activeSourceID == brief.id.uuidString,
                onAskSterlingBreakdown: {
                    Task { await store.runSterlingBreakdown(for: brief.id) }
                },
                onGenerateCaseSocratic: {
                    Task { await store.generateCaseSocraticDrill(for: brief.id) }
                },
                onEvaluateCaseSocratic: { questionId in
                    Task { await store.evaluateCaseSocraticAnswer(briefId: brief.id, questionId: questionId) }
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
                            "Conduct a Socratic cold-call cross-examination on my brief for \(brief.document.title). Challenge one specific link between facts, rule, and holding in 2–4 concise, complete sentences, then wait for my response."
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
                                text: rec.verification.isPassed ? "Sources Verified" : "Review Sources",
                                tint: rec.verification.isPassed ? ChambersEditorialTheme.verified : ChambersEditorialTheme.caution
                            )
                            Spacer()
                            Text("\(rec.verification.citationsVerifiedCount) of \(rec.verification.citationsTotalCount) quotes")
                                .font(ScholarType.caption.monospacedDigit())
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
                    .chambersGlassWell(cornerRadius: 12)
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
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 7)
                            .chambersGlassAction(prominent: true, tint: themeAccent)
                        }
                        .buttonStyle(.plain)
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
                    ScholarPill(text: q.stage, tint: ChambersEditorialTheme.accent)
                    Spacer()
                    Text("p. \(q.anchorPage)")
                        .font(ScholarType.citation)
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
                    .chambersGlassWell(cornerRadius: 12)

                HStack {
                    DisclosureGroup("Show Model Guidance") {
                        ChambersProseView(text: q.modelGuidance)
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
                            .padding(.vertical, 7)
                            .chambersGlassAction(prominent: true, tint: themeAccent)
                    }
                    .buttonStyle(.plain)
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
                        ChambersProseView(text: feedback)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .chambersGlassWell(cornerRadius: 12, tint: themeAccent)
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

    private var activeAssistantDisplayName: String {
        store.brainPickerModels.first(where: { $0.id == store.selectedModelID })?.name ?? "Law Assistant"
    }

    private var askSterlingContent: some View {
        VStack(spacing: 12) {
            // Compact Floating Consultation Header
            ScholarCard(padding: 12, cornerRadius: 20) {
                VStack(alignment: .leading, spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            earlGreyIdentityHeader
                            Spacer(minLength: 8)
                            earlGreyToolbarControls
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            earlGreyIdentityHeader
                            earlGreyToolbarControls
                        }
                    }

                    if store.resolvedAskGuidedBrief != nil || store.resolvedAskLegacyRecord != nil {
                        ScrollView(.horizontal, showsIndicators: false) {
                            ChambersGlassContainer(spacing: 8) {
                                HStack(spacing: 8) {
                                    seminarPrepChip("Explain in Plain English") {
                                        "Explain \(store.resolvedAskContextLabel) in clear, plain English for a law student: what happened, what the court decided, and why it matters."
                                    }
                                    seminarPrepChip("Seminar Framing") {
                                        "Help me speak knowledgeably about \(store.resolvedAskContextLabel) in seminar. Give me the core rule, key factual anchors, and how to articulate the court's reasoning naturally."
                                    }
                                    seminarPrepChip("Cold-Call Prep") {
                                        "What are the 2 hardest cold-call questions a professor might ask about \(store.resolvedAskContextLabel), and how should I approach answering them?"
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Conversational Dialogue Stream
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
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
                        earlGreyEmptyConsultationView
                    } else {
                        ForEach(store.directMessages) { msg in
                            conversationalTurnRow(msg)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
            .chambersInteractiveScroll()
            .defaultScrollAnchor(.bottom)
            .frame(maxHeight: .infinity)

            // Floating Liquid Glass Composer Dock
            ScholarCard(padding: 10, cornerRadius: 22) {
                VStack(alignment: .leading, spacing: 8) {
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
                            .disabled(store.isExtractingSchedule || store.isBusy)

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
                        .chambersGlassWell(cornerRadius: 10)
                    }

                    ForEach(store.pendingDocuments) { document in
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text").foregroundStyle(themeAccent)
                            Text(document.name).lineLimit(1)
                            Spacer()
                            Button { store.removePendingDocument(document.id) } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isBusy)
                        }
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .chambersGlassWell(cornerRadius: 10)
                    }

                    if let status = store.documentUploadStatus {
                        HStack {
                            Text(status)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            if store.isUploadingDocument {
                                Spacer()
                                Button("Stop") { store.cancelDocumentUpload() }
                                    .font(ScholarType.caption)
                            }
                        }
                    }

                    TextField("Talk through a case, rule, or reading with Earl Grey...", text: $store.directPrompt, axis: .vertical)
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(1...5)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .chambersGlassWell(cornerRadius: 16)

                    ChambersGlassContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            #if canImport(PhotosUI)
                            PhotosPicker(selection: $uiState.selectedPhotoItem, matching: .images) {
                                Label("Photo", systemImage: "photo.badge.plus")
                                    .font(ScholarType.caption.weight(.medium))
                                    .foregroundStyle(themeAccent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .chambersGlassAction(tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isBusy || store.isUploadingDocument)
                            #endif

                            Button {
                                uiState.showImageImporter = true
                            } label: {
                                Label("Attach", systemImage: "paperclip")
                                    .font(ScholarType.caption.weight(.medium))
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .chambersGlassAction()
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isBusy || store.isUploadingDocument)

                            if voice.state.isActive {
                                Text(voice.state.label)
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                    .lineLimit(1)
                            } else if store.isBusy {
                                Text("Reviewing…")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(themeAccent)
                                    .lineLimit(1)
                            }

                            Spacer()

                            Button {
                                chambersDismissKeyboard()
                                if store.isBusy { store.cancelDirectAsk() }
                                else { Task { await store.sendDirectAsk() } }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: store.isBusy ? "stop.fill" : "arrow.up")
                                        .font(.caption.weight(.bold))
                                    Text(store.isBusy ? "Stop" : "Send")
                                        .font(ScholarType.subhead.weight(.semibold))
                                }
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 15)
                                .padding(.vertical, 7)
                                .chambersGlassAction(prominent: true, tint: store.isBusy ? ChambersEditorialTheme.caution : themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(store.isUploadingDocument || (!store.isBusy && store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: 980, maxHeight: .infinity)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }

    private var earlGreyIdentityHeader: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(themeAccent.opacity(0.16))
                Image(systemName: "scale.3d")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(themeAccent)
            }
            .frame(width: 34, height: 34)
            .chambersGlassAction(tint: themeAccent)

            VStack(alignment: .leading, spacing: 2) {
                Text("Earl Grey")
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(1)

                Menu {
                    Button {
                        store.includeActiveCaseContext = true
                        store.askContextTarget = .activeCaseDesk
                    } label: {
                        Text("Active Case Desk (\(activeDeskDisplayTitle))")
                    }
                    ForEach(store.guidedBriefs) { brief in
                        Button {
                            store.includeActiveCaseContext = true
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
                            store.includeActiveCaseContext = true
                            store.askContextTarget = .legacyRecord(rec.recordId)
                        } label: {
                            Text("\(rec.sourceTitle) (Archived)")
                        }
                    }
                    Divider()
                    Button {
                        store.includeActiveCaseContext = false
                        store.askContextTarget = .none
                    } label: {
                        Text("General Legal Study (No Case)")
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(store.includeActiveCaseContext ? store.resolvedAskContextLabel : "General Legal Study")
                            .font(ScholarType.caption)
                            .foregroundStyle(themeAccent)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(themeAccent.opacity(0.85))
                    }
                }
            }
        }
    }

    private var earlGreyToolbarControls: some View {
        ChambersGlassContainer(spacing: 8) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(store.brainPickerModels) { model in
                        Button {
                            store.selectModel(model.id)
                        } label: {
                            if model.id == store.selectedModelID {
                                Label(model.name, systemImage: "checkmark")
                            } else {
                                Text(model.name)
                            }
                        }
                    }
                    Divider()
                    Button {
                        Task { await store.refreshAvailableModels() }
                    } label: {
                        Label("Refresh Available Modes", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.isRefreshingModels || store.workspacePolicy == .strictNoAI)
                } label: {
                    HStack(spacing: 5) {
                        Text(activeAssistantDisplayName)
                            .lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                    }
                    .font(ScholarType.caption.weight(.semibold))
                    .foregroundStyle(themeAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .chambersGlassAction(tint: themeAccent)
                }
                .disabled(store.isBusy)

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
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            .frame(width: 30, height: 30)
                            .chambersGlassAction()
                    }
                    .accessibilityLabel("Past Conversations")
                }

                Button {
                    chambersDismissKeyboard()
                    store.startNewConversation()
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .frame(width: 30, height: 30)
                        .chambersGlassAction()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New Conversation")
            }
        }
    }

    private var earlGreyEmptyConsultationView: some View {
        ScholarCard(accentBorder: themeAccent.opacity(0.24), padding: 20) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Good to see you in Chambers.")
                        .font(ScholarType.sectionTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("We can walk through \(store.resolvedAskContextLabel) together—plain-English case framing, cold-call rehearsals, or turning an attached reading schedule into a study plan.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)
                }

                ChambersGlassContainer(spacing: 8) {
                    VStack(alignment: .leading, spacing: 8) {
                        starterPromptButton("Walk me through what the court actually decided and why.")
                        starterPromptButton("How should I explain the core rule cleanly in class?")
                        starterPromptButton("Give me a quick two-question cold-call warm-up.")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func starterPromptButton(_ prompt: String) -> some View {
        Button {
            chambersDismissKeyboard()
            Task { await store.sendDirectAsk(prompt) }
        } label: {
            HStack(spacing: 8) {
                Text("“\(prompt)”")
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "arrow.up.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(themeAccent)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .chambersGlassAction(tint: themeAccent, cornerRadius: 14)
        }
        .buttonStyle(.plain)
        .disabled(store.isBusy)
    }

    @ViewBuilder
    private func conversationalTurnRow(_ msg: DirectDeskMessage) -> some View {
        if msg.isUser {
            HStack {
                Spacer(minLength: 42)
                ScholarCard(accentBorder: themeAccent.opacity(0.35), padding: 14, cornerRadius: 20) {
                    VStack(alignment: .trailing, spacing: 8) {
                        if let data = msg.imageData {
                            messageThumbnail(data)
                        }
                        if let att = msg.attachmentLabel {
                            ScholarPill(text: att, tint: themeAccent)
                        }
                        if !msg.text.isEmpty {
                            Text(msg.text)
                                .font(ScholarType.body)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineSpacing(3)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .frame(maxWidth: 640, alignment: .trailing)
            }
        } else {
            HStack {
                ScholarCard(accentBorder: themeAccent.opacity(0.24), padding: 16, cornerRadius: 20) {
                    HStack(alignment: .top, spacing: 12) {
                        Rectangle()
                            .fill(themeAccent.opacity(0.60))
                            .frame(width: 2.5)
                            .clipShape(Capsule())
                            .padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Text("Earl Grey")
                                    .font(ScholarType.cardHeading)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                                if let modelID = msg.modelID {
                                    Text("· \(CharlesProMobileStore.shortModelLabel(modelID))")
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                }

                                Spacer()

                                if (msg.completionState == nil || msg.completionState == "complete"), !msg.text.isEmpty {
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

                            if let thinking = msg.thinking, !thinking.isEmpty {
                                DisclosureGroup("Reasoning notes") {
                                    Text(thinking)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                        .lineSpacing(2.5)
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.top, 4)
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                .tint(themeAccent)
                            }

                            if msg.completionState == "streaming", msg.text.isEmpty {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("Earl Grey is considering your question…")
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                }
                                .padding(.vertical, 4)
                            }

                            if msg.completionState == "stopped" || msg.completionState == "failed" {
                                Text(msg.completionState == "stopped" ? "Paused · Partial note preserved" : "Connection interrupted · Partial note preserved")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.caution)
                            }

                            if !msg.text.isEmpty {
                                ChambersProseView(text: msg.text)
                            }
                        }
                    }
                }
                .frame(maxWidth: 780, alignment: .leading)
                Spacer(minLength: 18)
            }
        }
    }

    @ViewBuilder
    private func messageThumbnail(_ data: Data) -> some View {
        #if canImport(UIKit)
        if let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        #elseif canImport(AppKit)
        if let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        #endif
    }

    @ViewBuilder
    private var brainPicker: some View {
        HStack(spacing: 8) {
            Picker("Mode", selection: Binding(get: { store.selectedModelID }, set: { store.selectModel($0) })) {
                ForEach(store.brainPickerModels) { model in
                    Text(model.name).tag(model.id)
                }
            }
            .pickerStyle(.menu)
            .font(ScholarType.subhead)
            .tint(themeAccent)
            .disabled(store.isBusy)
            Spacer()
            Button { Task { await store.refreshAvailableModels() } } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .foregroundStyle(themeAccent)
            .disabled(store.isRefreshingModels || store.isBusy || store.workspacePolicy == .strictNoAI)
            .accessibilityLabel("Refresh available assistant modes")
        }
    }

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
                        .font(ScholarType.caption.weight(.medium))
                        .foregroundStyle(themeAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .chambersGlassAction(tint: themeAccent)
                }
                .buttonStyle(.plain)
            }
        }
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
                                if brief.sterlingBreakdown != nil {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(themeAccent)
                                } else {
                                    Text("Brief")
                                        .font(ScholarType.caption.weight(.medium))
                                        .foregroundStyle(themeAccent)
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
                    Text("Configure your appearance, course study rules, and private Earl Grey connection.")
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
                ScholarEyebrow(text: "About Chambers")
                LabeledContent("Version", value: ChambersBuildInfo.current.version)
                LabeledContent("Build", value: ChambersBuildInfo.current.build)
                if !ChambersBuildInfo.current.releaseName.isEmpty {
                    Text(ChambersBuildInfo.current.releaseName)
                        .foregroundStyle(themeAccent)
                    Text("Release: \(ChambersBuildInfo.current.releaseDate)")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }
                Button("Copy Build Info") {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = ChambersBuildInfo.current.copyDescription
                    #elseif canImport(AppKit)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(ChambersBuildInfo.current.copyDescription, forType: .string)
                    #endif
                }
                .foregroundStyle(themeAccent)
            }
            .font(ScholarType.subhead)
            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
            .textSelection(.enabled)
        }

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
                ScholarEyebrow(text: "Course Study Rules")
                Picker(
                    "Study Mode",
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
                .tint(store.workspacePolicy == .strictNoAI ? ChambersEditorialTheme.caution : themeAccent)
                Text(store.workspacePolicy.guidance)
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }
        }

        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Earl Grey Connection")
                Picker(
                    "Server Profile",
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
                .tint(themeAccent)

                if store.config.selectedBackend == .omen {
                    styledHostField(
                        placeholder: "Server Address (HTTPS)",
                        text: $store.config.omenURL,
                        isURL: true
                    )
                } else {
                    styledHostField(
                        placeholder: "Alternate Server Address (HTTPS)",
                        text: $store.config.primaryURL,
                        isURL: true
                    )
                }

                brainPicker
                if store.config.selectedBackend == .omen {
                    Toggle("Use OMEN priority routing", isOn: $store.config.usePriorityRouter)
                        .font(ScholarType.subhead)
                        .tint(themeAccent)
                }
                if let discovery = store.modelDiscoveryStatus {
                    Text(discovery)
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

                SecureField("Access Key", text: $store.config.bearerToken)
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .chambersGlassWell(cornerRadius: 12)

                HStack(spacing: 12) {
                    Button("Save Settings") {
                        store.saveConfig()
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(themeAccent)

                    Button(store.isTestingConnection ? "Checking..." : "Test Connection") {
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
                    placeholder: "Custom Voice Address (Optional)",
                    text: $voice.config.primaryVoiceURL,
                    isURL: true
                )
                styledHostField(
                    placeholder: "Alternate Voice Address (Optional)",
                    text: $voice.config.fallbackVoiceURL,
                    isURL: true
                )
                SecureField("Voice Access Key (Optional)", text: $voice.config.voiceToken)
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .chambersGlassWell(cornerRadius: 12)

                Stepper(
                    value: $voice.config.playbackRate,
                    in: 0.85...1.30,
                    step: 0.02
                ) {
                    Text(String(format: "Speaking Pace: %.2fx", voice.config.playbackRate))
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }

                HStack(spacing: 12) {
                    Button("Save Voice Settings") {
                        voice.saveConfig()
                    }
                    .font(ScholarType.subhead)
                    .foregroundStyle(themeAccent)

                    Button(voice.isTestingConnection ? "Checking..." : "Test Voice") {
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

                DisclosureGroup("Built-In Device Voice") {
                    EarlGreyVoiceSettingsSection(voiceService: voiceService)
                        .padding(.top, 6)
                }
                .font(ScholarType.caption)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                .tint(themeAccent)
            }
        }

        ScholarCard {
            DisclosureGroup("Archived Sessions", isExpanded: $uiState.showAdvancedSettings) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Import previously saved study files or reopen archived cases.")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                    HStack(spacing: 12) {
                        Button("Import Session File") {
                            store.showJSONImporter = true
                        }
                        .font(ScholarType.caption)
                        .foregroundStyle(themeAccent)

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
                                    Text(rec.verification.isPassed ? "Ready" : "Review")
                                        .font(ScholarType.caption)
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
            .tint(themeAccent)
        }
    }

    @ViewBuilder
    private func styledHostField(placeholder: String, text: Binding<String>, isURL: Bool) -> some View {
        let base = TextField(placeholder, text: text)
            .font(ScholarType.subhead)
            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
            .autocorrectionDisabled()
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .chambersGlassWell(cornerRadius: 12)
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
                                pullCourtFormButton
                                Button("Ask Earl Grey") {
                                    store.selectedTab = .ask
                                }
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .chambersGlassAction(prominent: true, tint: themeAccent)
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 10) {
                                    newOpinionPDFButton
                                    pullPublicCaseButton
                                }
                                HStack(spacing: 10) {
                                    pullCourtFormButton
                                    Button("Ask Earl Grey") {
                                        store.selectedTab = .ask
                                    }
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .chambersGlassAction(prominent: true, tint: themeAccent)
                                }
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
                                                    .font(ScholarType.citation)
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
                                                        .padding(.horizontal, 13)
                                                        .padding(.vertical, 7)
                                                        .chambersGlassAction(prominent: true, tint: themeAccent)
                                                }
                                                .buttonStyle(.plain)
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

    // MARK: - Illinois & Federal Court Forms Browser Sheet

    private var courtFormsSheet: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                VStack(spacing: 10) {
                    Picker("Court Forms Source", selection: $uiState.courtFormsTab) {
                        ForEach(CourtFormsSourceTab.allCases, id: \.self) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if uiState.courtFormsTab == .catalog {
                        CourtFormsArchiveCatalogView(formsStore: store.courtFormsStore) {
                            store.showCourtFormSearchSheet = false
                            store.selectedTab = .forms
                            uiState.splitVisibility = .detailOnly
                        }
                    } else {
                        #if canImport(WebKit)
                        PublicLegalBrowserContainerView(
                            model: formsBrowserModel,
                            bookmarks: PublicLegalBookmark.courtFormDefaults,
                            searchPlaceholder: "URL or Federal / State court form...",
                            onImportPDFData: { pdfData, title, sourceURL in
                                do {
                                    _ = try store.courtFormsStore.importFormPDFData(
                                        pdfData,
                                        title: title,
                                        sourceURL: sourceURL
                                    )
                                    store.showCourtFormSearchSheet = false
                                    store.selectedTab = .forms
                                    uiState.splitVisibility = .detailOnly
                                } catch {
                                    store.courtFormsStore.errorMessage = error.localizedDescription
                                    formsBrowserModel.statusMessage = error.localizedDescription
                                }
                            },
                            onError: { message in
                                store.courtFormsStore.errorMessage = message
                                formsBrowserModel.statusMessage = message
                            }
                        )
                        #else
                        ContentUnavailableView("Web Reader Unavailable", systemImage: "safari")
                        #endif
                    }
                }
            }
            .navigationTitle("Court Forms")
            .chambersKeyboardDismissToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { store.showCourtFormSearchSheet = false }
                }
                ToolbarItem(placement: .automatic) {
                    Button {
                        store.showCourtFormSearchSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            store.showCourtFormFileImporter = true
                        }
                    } label: {
                        Label("From Files", systemImage: "doc.badge.plus")
                    }
                    .foregroundStyle(themeAccent)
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
                .font(ScholarType.citation)
                .foregroundStyle(ChambersEditorialTheme.accent)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .chambersGlassAction(tint: themeAccent)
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
