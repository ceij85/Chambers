import SwiftUI

#if os(iOS) || os(macOS)

// MARK: - ABA Model Rules & Illinois ARDC Rules Workspace
// Fast keyword search across ABA Model Rules (Preamble–8.5) and Illinois ARDC /
// Article VIII provisions, live update checks against official portals, in-app
// web viewing, and one-tap handoff to Earl Grey.

public struct EthicsRulesWorkspaceView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var ethicsStore: EthicsRulesStore
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    #if canImport(WebKit)
    @StateObject private var ruleBrowserModel = PublicLegalBrowserModel(
        initialURLString: "https://www.iardc.org/Rules",
        initialTitle: "Illinois ARDC Rules"
    )
    @State private var activePortalTitle: String = "Official Rules"
    @State private var activePortalId: String? = nil
    @State private var showPortalBrowserSheet: Bool = false
    #endif

    public init(store: CharlesProMobileStore) {
        self.store = store
        self.ethicsStore = store.ethicsRulesStore
    }

    private var themeAccent: Color { backdropStyle.themeAccent }

    public var body: some View {
        Group {
            #if os(iOS)
            if horizontalSizeClass == .compact {
                compactLayout
            } else {
                splitLayout
            }
            #else
            splitLayout
            #endif
        }
        .background(Color.clear)
        .task {
            await ethicsStore.checkUpdatesIfStale()
        }
        #if canImport(WebKit)
        .sheet(isPresented: $showPortalBrowserSheet) {
            portalBrowserSheet
                .environment(\.chambersBackdropStyle, store.backdropStyle)
                .tint(themeAccent)
                .preferredColorScheme(store.backdropStyle.prefersLightAppearance ? .light : .dark)
        }
        #endif
    }

    // MARK: - Split Layout (iPad & Mac)

    private var splitLayout: some View {
        VStack(spacing: 0) {
            searchAndUpdateHeader
                .padding(.horizontal, 20)
                .padding(.top, 14)
                .padding(.bottom, 10)

            Divider().opacity(0.18)

            HStack(spacing: 0) {
                ScrollView {
                    ruleResultsList(compact: false)
                        .padding(16)
                }
                .chambersInteractiveScroll()
                .frame(minWidth: 290, idealWidth: 360, maxWidth: 420)

                Divider().opacity(0.18)

                ScrollView {
                    if let rule = ethicsStore.selectedRule {
                        ruleDetailView(rule)
                            .padding(20)
                    } else {
                        emptySearchCard
                            .padding(20)
                    }
                }
                .chambersInteractiveScroll()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Compact Layout (iPhone)

    private var compactLayout: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                searchAndUpdateHeader

                if let rule = ethicsStore.selectedRule {
                    ruleDetailView(rule)
                }

                ruleResultsList(compact: true)
            }
            .padding(16)
        }
        .chambersInteractiveScroll()
    }

    // MARK: - Search & Live Update Header

    private var searchAndUpdateHeader: some View {
        ScholarCard(padding: 14) {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        searchField
                        checkUpdatesButton
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        searchField
                        checkUpdatesButton
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(EthicsJurisdictionFilter.allCases) { filter in
                            let selected = ethicsStore.jurisdictionFilter == filter
                            Button {
                                ethicsStore.jurisdictionFilter = filter
                            } label: {
                                Text(filter.rawValue)
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(selected ? Color.white : ChambersEditorialTheme.inkSecondary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .chambersGlassAction(prominent: selected, tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer(minLength: 12)

                        Text("\(ethicsStore.filteredRules.count) rules")
                            .font(ScholarType.caption.monospacedDigit())
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ethicsStore.sourceStatuses) { status in
                            let badgeColor: Color = {
                                switch status.state {
                                case .upToDate: return ChambersEditorialTheme.verified
                                case .updateAvailable: return ChambersEditorialTheme.caution
                                case .offline: return ChambersEditorialTheme.inkTertiary
                                case .unchecked: return themeAccent
                                }
                            }()
                            Button {
                                openPortalURL(status.url, title: status.name, sourceId: status.id)
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(badgeColor)
                                        .frame(width: 7, height: 7)
                                    Text(status.name)
                                        .font(ScholarType.caption.weight(.semibold))
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    Text(status.state.label)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(badgeColor)
                                }
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .chambersGlassAction(tint: badgeColor)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if let summary = ethicsStore.lastUpdateCheckSummary, !summary.isEmpty {
                    Text(summary)
                        .font(ScholarType.caption)
                        .foregroundStyle(ethicsStore.hasUpdatesAvailable ? ChambersEditorialTheme.caution : ChambersEditorialTheme.inkSecondary)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            TextField("Search keywords, Rule #, ABA, ARDC, IOLTA, Himmel, 711...", text: $ethicsStore.searchQuery)
                .font(ScholarType.body)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .autocorrectionDisabled()
            if !ethicsStore.searchQuery.isEmpty {
                Button {
                    ethicsStore.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .chambersGlassWell(cornerRadius: 12)
    }

    private var checkUpdatesButton: some View {
        Button {
            Task { await ethicsStore.checkForUpdates(force: true) }
        } label: {
            HStack(spacing: 6) {
                if ethicsStore.isCheckingUpdates {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                }
                Text(ethicsStore.isCheckingUpdates ? "Checking…" : "Check Updates")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .font(ScholarType.caption.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
        .disabled(ethicsStore.isCheckingUpdates)
    }

    // MARK: - Rule Results List

    @ViewBuilder
    private func ruleResultsList(compact: Bool) -> some View {
        let matches = ethicsStore.filteredRules
        if matches.isEmpty {
            emptySearchCard
        } else {
            LazyVStack(alignment: .leading, spacing: 10) {
                if compact {
                    ScholarEyebrow(text: "Matching Rules (\(matches.count))")
                        .padding(.horizontal, 4)
                }
                ForEach(matches) { rule in
                    let isSelected = ethicsStore.selectedRule?.id == rule.id
                    Button {
                        ethicsStore.selectedRuleId = rule.id
                    } label: {
                        ScholarCard(
                            accentBorder: isSelected ? themeAccent.opacity(0.6) : nil,
                            padding: 13,
                            interactive: true
                        ) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    ScholarPill(text: rule.citation, tint: themeAccent)
                                    ScholarPill(text: rule.jurisdiction, tint: ChambersEditorialTheme.inkSecondary)
                                    Spacer()
                                }
                                Text(rule.title)
                                    .font(ScholarType.cardHeading)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .multilineTextAlignment(.leading)
                                Text(rule.category)
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptySearchCard: some View {
        ScholarCard(padding: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text("No matching rules.")
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                Text("Try keywords like confidentiality, conflict, IOLTA, Himmel, candor, fee, UPL, or rule numbers like 1.6, 3.3, 711, or 8.3.")
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }
        }
    }

    // MARK: - Rule Inspector Detail

    private func ruleDetailView(_ rule: EthicsRuleItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScholarCard(accentBorder: themeAccent.opacity(0.35), padding: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        ScholarPill(text: rule.citation, tint: themeAccent)
                        ScholarPill(text: rule.jurisdiction, tint: ChambersEditorialTheme.inkSecondary)
                        Spacer()
                        Text(rule.category)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    }

                    Text(rule.title)
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                    VStack(alignment: .leading, spacing: 6) {
                        ScholarEyebrow(text: "Rule Standard")
                        ChambersProseView(text: rule.summary)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        ScholarEyebrow(text: "Illinois & ARDC Notes")
                        ChambersProseView(text: rule.illinoisDistinction)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .chambersGlassWell(cornerRadius: 12, tint: themeAccent)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(rule.keywords, id: \.self) { kw in
                                Button {
                                    ethicsStore.searchQuery = kw
                                } label: {
                                    Text(kw)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(themeAccent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .chambersGlassAction(tint: themeAccent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    ChambersGlassContainer(spacing: 10) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                openSourceButton(title: rule.matchesABAScope ? "Open ABA Text" : "Open ARDC Text", url: rule.sourceURL)
                                if rule.secondaryURL != rule.sourceURL {
                                    openSourceButton(title: "Illinois Art. VIII", url: rule.secondaryURL)
                                }
                                askEarlGreyRuleButton(rule)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                openSourceButton(title: rule.matchesABAScope ? "Open ABA Text" : "Open ARDC Text", url: rule.sourceURL)
                                if rule.secondaryURL != rule.sourceURL {
                                    openSourceButton(title: "Illinois Art. VIII", url: rule.secondaryURL)
                                }
                                askEarlGreyRuleButton(rule)
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private func openSourceButton(title: String, url: String) -> some View {
        Button {
            openPortalURL(url, title: title, sourceId: nil)
        } label: {
            Label(title, systemImage: "safari")
                .font(ScholarType.subhead.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private func askEarlGreyRuleButton(_ rule: EthicsRuleItem) -> some View {
        Button {
            store.directPrompt = "Compare ABA and Illinois ARDC requirements under \(rule.citation) (\(rule.title)) and highlight key compliance points."
            store.selectedTab = .ask
        } label: {
            Label("Ask Earl Grey", systemImage: "bubble.left.and.text.bubble.right")
                .font(ScholarType.subhead.weight(.semibold))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private func openPortalURL(_ urlString: String, title: String, sourceId: String?) {
        #if canImport(WebKit)
        activePortalTitle = title
        activePortalId = sourceId
        ruleBrowserModel.urlText = urlString
        ruleBrowserModel.navigate(to: urlString)
        showPortalBrowserSheet = true
        if let sourceId {
            ethicsStore.markSourceReviewed(sourceId: sourceId)
        }
        #endif
    }

    #if canImport(WebKit)
    private var portalBrowserSheet: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop(style: store.backdropStyle)
                PublicLegalBrowserContainerView(
                    model: ruleBrowserModel,
                    bookmarks: [
                        PublicLegalBookmark(
                            id: "aba-toc",
                            title: "ABA Model Rules",
                            urlString: "https://www.americanbar.org/groups/professional_responsibility/publications/model_rules_of_professional_conduct/model_rules_of_professional_conduct_table_of_contents/"
                        ),
                        PublicLegalBookmark(
                            id: "il-art8",
                            title: "IL Supreme Court Art. VIII",
                            urlString: "https://www.illinoiscourts.gov/rules/supreme-court-rules?a=viii"
                        ),
                        PublicLegalBookmark(
                            id: "ardc-rules",
                            title: "Illinois ARDC Rules",
                            urlString: "https://www.iardc.org/Rules"
                        )
                    ],
                    searchPlaceholder: "ABA / ARDC / Illinois Supreme Court URL...",
                    onImportPDFData: { pdfData, title, sourceURL in
                        if store.importCapturedWebOpinionPDF(pdfData, title: title, sourceURL: sourceURL) != nil {
                            showPortalBrowserSheet = false
                            store.selectedTab = .brief
                        }
                    },
                    onError: { msg in
                        ruleBrowserModel.statusMessage = msg
                    }
                )
            }
            .navigationTitle(activePortalTitle)
            .chambersKeyboardDismissToolbar()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showPortalBrowserSheet = false }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 640, minHeight: 580)
        #endif
    }
    #endif
}

#endif
