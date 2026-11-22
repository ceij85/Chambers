import SwiftUI
import UniformTypeIdentifiers

#if os(iOS) || os(macOS)

// MARK: - Adaptive iPhone & iPad Root View
// iPad (.regular): 2-column split desk matching CharlesProMac.
// iPhone (.compact): Clean bottom TabView for one-handed study on the go.

public struct CharlesProAppleRootView: View {
    @ObservedObject var store: CharlesProMobileStore

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    public init(store: CharlesProMobileStore) {
        self.store = store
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
        .preferredColorScheme(.dark)
        .fileImporter(
            isPresented: $store.showJSONImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let first = urls.first {
                store.importSessionJSON(from: first)
            }
        }
    }

    // MARK: - iPhone Layout (Compact Tab Bar)

    private var iPhoneTabLayout: some View {
        TabView(selection: $store.selectedTab) {
            briefTab
                .tabItem { Label(MobileWorkspaceTab.brief.rawValue, systemImage: MobileWorkspaceTab.brief.systemImage) }
                .tag(MobileWorkspaceTab.brief)

            teachTab
                .tabItem { Label(MobileWorkspaceTab.teach.rawValue, systemImage: MobileWorkspaceTab.teach.systemImage) }
                .tag(MobileWorkspaceTab.teach)

            challengeTab
                .tabItem { Label(MobileWorkspaceTab.challenge.rawValue, systemImage: MobileWorkspaceTab.challenge.systemImage) }
                .tag(MobileWorkspaceTab.challenge)

            askTab
                .tabItem { Label(MobileWorkspaceTab.ask.rawValue, systemImage: MobileWorkspaceTab.ask.systemImage) }
                .tag(MobileWorkspaceTab.ask)

            queueAndSettingsTab
                .tabItem { Label(MobileWorkspaceTab.desk.rawValue, systemImage: MobileWorkspaceTab.desk.systemImage) }
                .tag(MobileWorkspaceTab.desk)
        }
        .tint(ScholarPalette.brass)
    }

    // MARK: - iPad / Mac Split Layout

    private var iPadSplitLayout: some View {
        NavigationSplitView {
            ZStack {
                ScholarBackdrop()
                queueAndSettingsContent
            }
            .navigationTitle("Charles Pro")
        } detail: {
            ZStack {
                ScholarBackdrop()
                VStack(spacing: 0) {
                    Picker("Stage", selection: $store.selectedTab) {
                        Text("Brief").tag(MobileWorkspaceTab.brief)
                        Text("Teach").tag(MobileWorkspaceTab.teach)
                        Text("Challenge").tag(MobileWorkspaceTab.challenge)
                        Text("Ask Charles").tag(MobileWorkspaceTab.ask)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)

                    switch store.selectedTab {
                    case .brief: briefContent
                    case .teach: teachContent
                    case .challenge: challengeContent
                    case .ask: askContent
                    case .desk: queueAndSettingsContent
                    }
                }
            }
        }
        .tint(ScholarPalette.brass)
    }

    // MARK: - Tab Wrappers

    private var briefTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop()
                briefContent
            }
            .navigationTitle(store.selectedRecord?.sourceTitle ?? "Case Brief")
            .toolbar {
                if store.selectedRecord != nil {
                    ToolbarItem(placement: .automatic) {
                        Button("Copy") { store.copySelectedAnalysisForPages() }
                            .foregroundStyle(ScholarPalette.brass)
                    }
                }
            }
        }
    }

    private var teachTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop()
                teachContent
            }
            .navigationTitle("Teach")
        }
    }

    private var challengeTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop()
                challengeContent
            }
            .navigationTitle("Challenge")
        }
    }

    private var askTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop()
                askContent
            }
            .navigationTitle("Ask Charles")
        }
    }

    private var queueAndSettingsTab: some View {
        NavigationStack {
            ZStack {
                ScholarBackdrop()
                queueAndSettingsContent
            }
            .navigationTitle("Queue & Tailscale")
        }
    }

    // MARK: - Brief Content

    private var briefContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let rec = store.selectedRecord {
                    let unverified = rec.verification.citationResults.filter { !$0.verified }
                    ScholarCard(accentBorder: rec.verification.isPassed ? ScholarPalette.verified : ScholarPalette.warning) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ScholarPill(
                                    text: rec.verification.isPassed ? "SOURCE CHECK PASSED" : "DIRECT READING CHECK",
                                    tint: rec.verification.isPassed ? ScholarPalette.verified : ScholarPalette.warning,
                                    monospaced: true
                                )
                                Spacer()
                                Text("\(rec.verification.citationsVerifiedCount)/\(rec.verification.citationsTotalCount) quotes")
                                    .font(ScholarType.mono)
                                    .foregroundStyle(ScholarPalette.inkMuted)
                            }
                            if !unverified.isEmpty {
                                ForEach(unverified) { cite in
                                    Text("p. \(cite.claimedPage) (\(cite.claimedSpeaker)): “\(cite.quote)”")
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(ScholarPalette.inkSecondary)
                                }
                            }
                        }
                    }

                    ScholarCard {
                        VStack(alignment: .leading, spacing: 12) {
                            ScholarEyebrow(text: "Structured Case Brief")
                            ForEach(["facts", "issue", "rule", "application", "conclusion"], id: \.self) { key in
                                if let val = rec.analysis.irac[key], !val.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(key.uppercased())
                                            .font(ScholarType.eyebrow)
                                            .foregroundStyle(ScholarPalette.brass)
                                        Text(val)
                                            .font(ScholarType.body)
                                            .foregroundStyle(ScholarPalette.inkPrimary)
                                            .lineSpacing(3)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    emptyMobileCard
                }
            }
            .padding(16)
        }
    }

    // MARK: - Teach Content

    private var teachContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let rec = store.selectedRecord {
                    ScholarCard {
                        VStack(alignment: .leading, spacing: 10) {
                            ScholarEyebrow(text: "Doctrinal Overview")
                            Text(rec.teachingSession.overview)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .lineSpacing(3)
                            ForEach(Array(rec.teachingSession.controllingPrinciples.enumerated()), id: \.offset) { i, p in
                                Text("\(i + 1). \(p)")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(ScholarPalette.inkSecondary)
                            }
                        }
                    }
                } else {
                    emptyMobileCard
                }
            }
            .padding(16)
        }
    }

    // MARK: - Challenge Content

    private var challengeContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let rec = store.selectedRecord {
                    ForEach(rec.teachingSession.socraticQuestions) { q in
                        ScholarCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    ScholarPill(text: q.stage, tint: ScholarPalette.brass, monospaced: true)
                                    Spacer()
                                    Text("p. \(q.anchorPage)")
                                        .font(ScholarType.mono)
                                        .foregroundStyle(ScholarPalette.inkMuted)
                                }
                                Text(q.prompt)
                                    .font(ScholarType.cardHeading)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                DisclosureGroup("Show Charles's Guidance") {
                                    Text(q.modelGuidance)
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(ScholarPalette.inkSecondary)
                                        .padding(.top, 4)
                                }
                                .font(ScholarType.caption)
                                .tint(ScholarPalette.brass)
                            }
                        }
                    }
                } else {
                    emptyMobileCard
                }
            }
            .padding(16)
        }
    }

    // MARK: - Ask Charles Content (Tailscale MacBook Pro 30B -> OMEN 8B)

    private var askContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let err = store.errorMessage {
                    ScholarCard(accentBorder: ScholarPalette.warning, padding: 12) {
                        Text(err)
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                    }
                }

                ForEach(store.directMessages) { msg in
                    ScholarCard(accentBorder: msg.isUser ? nil : ScholarPalette.brass) {
                        VStack(alignment: .leading, spacing: 6) {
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
                        }
                    }
                }

                ScholarCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Ask Charles a legal or study question...", text: $store.directPrompt, axis: .vertical)
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .lineLimit(2...6)

                        HStack {
                            Text(store.statusMessage)
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            Spacer()
                            Button {
                                Task { await store.sendDirectAsk() }
                            } label: {
                                Text(store.isBusy ? "Sending..." : "Ask")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(ScholarPalette.canvasDeep)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(ScholarPalette.brass))
                            }
                            .disabled(store.isBusy || store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - Queue & Tailscale Settings Content

    private var queueAndSettingsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScholarCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            ScholarEyebrow(text: "Deferred Learning Queue")
                            Spacer()
                            Button("Import JSON") { store.showJSONImporter = true }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.brass)
                            if !store.records.isEmpty {
                                Button("Clear") { store.archiveAllSessions() }
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ScholarPalette.inkMuted)
                            }
                        }

                        if store.records.isEmpty {
                            Text("Import a saved session JSON from iCloud Drive / Files to review briefs and Socratic drills offline.")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                        } else {
                            ForEach(store.records) { rec in
                                Button {
                                    store.selectedRecordId = rec.recordId
                                    store.selectedTab = .brief
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(rec.sourceTitle)
                                                .font(ScholarType.bodyMedium)
                                                .foregroundStyle(ScholarPalette.inkPrimary)
                                                .lineLimit(1)
                                            Text(rec.courseName.isEmpty ? "General Study" : rec.courseName)
                                                .font(ScholarType.caption)
                                                .foregroundStyle(ScholarPalette.inkMuted)
                                        }
                                        Spacer()
                                        Text(rec.verification.isPassed ? "VERIFIED" : "CHECK")
                                            .font(ScholarType.monoBold)
                                            .foregroundStyle(rec.verification.isPassed ? ScholarPalette.verified : ScholarPalette.warning)
                                    }
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                ScholarCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ScholarEyebrow(text: "Tailscale Private Hosts")
                        styledHostField(
                            placeholder: "MacBook Pro 30B HTTPS URL (Primary)",
                            text: $store.config.primaryURL,
                            isURL: true
                        )
                        styledHostField(
                            placeholder: "OMEN 8B HTTPS URL (Fallback)",
                            text: $store.config.fallbackURL,
                            isURL: true
                        )
                        SecureField("Bearer Token (optional)", text: $store.config.bearerToken)
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ScholarPalette.canvasDeep.opacity(0.65))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(ScholarPalette.inkMuted.opacity(0.35), lineWidth: 1)
                                    )
                            )

                        HStack(spacing: 12) {
                            Button("Save Settings") {
                                store.saveConfig()
                            }
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.brass)

                            Button(store.isTestingConnection ? "Testing..." : "Test Connection") {
                                Task { await store.testConnection() }
                            }
                            .font(ScholarType.subhead)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                            .disabled(store.isTestingConnection)
                        }
                        .padding(.top, 2)

                        if let conn = store.connectionStatus {
                            Text(conn)
                                .font(ScholarType.caption)
                                .foregroundStyle(conn.contains("Connected") ? ScholarPalette.verified : ScholarPalette.warning)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func styledHostField(placeholder: String, text: Binding<String>, isURL: Bool) -> some View {
        let base = TextField(placeholder, text: text)
            .font(ScholarType.mono)
            .foregroundStyle(ScholarPalette.inkPrimary)
            .autocorrectionDisabled()
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(ScholarPalette.canvasDeep.opacity(0.65))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(ScholarPalette.inkMuted.opacity(0.35), lineWidth: 1)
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

    private var emptyMobileCard: some View {
        ScholarCard {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Charles Pro Mobile")
                Text("No session loaded yet.")
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                Text("Import a saved session JSON from your Mac (via iCloud Drive / Files) or switch to Ask Charles over Tailscale.")
                    .font(ScholarType.subhead)
                    .foregroundStyle(ScholarPalette.inkSecondary)
                Button("Import Saved Session (.json)") {
                    store.showJSONImporter = true
                }
                .font(ScholarType.bodyMedium)
                .foregroundStyle(ScholarPalette.brass)
            }
        }
    }
}
#endif
