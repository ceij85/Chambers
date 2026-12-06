import Foundation
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Multiplatform Chambers Store (iPhone, iPad, Mac, Apple Watch)
// Uses the selected private HTTPS Tailscale endpoint (OMEN by default),
// manages Guided Case Briefs with read-only opinion PDFs + Sterling Bridge verification,
// and preserves legacy Deferred Learning JSON records for offline study.

public enum InferenceAPIStyle: String, Equatable, Sendable {
    case openAICompatible
    case openWebUI
}

public enum AskSterlingContextTarget: Equatable, Hashable, Sendable {
    case activeCaseDesk
    case guidedBrief(UUID)
    case legacyRecord(String)
    case none
}

@MainActor
public final class CharlesProMobileStore: ObservableObject {
    @Published public var config: CharlesProEndpointConfig
    @Published public var records: [DeferredLearningRecord] = []
    @Published public var selectedRecordId: String?
    @Published public var guidedBriefs: [GuidedCaseBrief] = []
    @Published public var selectedGuidedBriefId: UUID?
    @Published public var askContextTarget: AskSterlingContextTarget = .activeCaseDesk
    @Published public var directMessages: [DirectDeskMessage] = []
    @Published public var conversations: [EarlConversationThread] = []
    @Published public var activeConversationId: UUID?
    @Published public var directPrompt: String = ""
    @Published public var includeActiveCaseContext: Bool = true
    @Published public var pendingAttachmentImageData: Data?
    @Published public var pendingAttachmentLabel: String?
    @Published public var availableModels: [HubModel] = HubModel.presets
    @Published public var isRefreshingModels = false
    @Published public var modelDiscoveryStatus: String?
    @Published public var pendingDocuments: [HubDocumentReference] = []
    @Published public var isUploadingDocument = false
    @Published public var documentUploadStatus: String?
    @Published public var showCaseLawSearchSheet: Bool = false
    @Published public var isSearchingCaseLaw: Bool = false
    @Published public var isImportingCaseLaw: Bool = false
    @Published public var caseLawSearchResults: [PublicCaseSearchResult] = []
    @Published public var caseLawStatus: String?
    @Published public var caseLawError: String?
    @Published public var savedScheduleCourses: [AcademicScheduleCourse] = []
    @Published public var pendingScheduleReviewCourses: [AcademicScheduleCourse]?
    @Published public var isExtractingSchedule: Bool = false
    @Published public var scheduleStatus: String?
    @Published public var isBusy: Bool = false
    @Published public var statusMessage: String = "Ready"
    @Published public var connectionStatus: String?
    @Published public var isTestingConnection: Bool = false
    @Published public var isBreakingDownOpinion: Bool = false
    @Published public var sterlingBreakdownStatus: String?
    @Published public var sterlingBreakdownError: String?
    @Published public var isGeneratingCaseSocratic: Bool = false
    @Published public var evaluatingCaseSocraticId: UUID?
    @Published public var caseSocraticError: String?
    @Published public var challengeDrafts: [String: String] = [:]
    @Published public var challengeFeedback: [String: String] = [:]
    @Published public var busyQuestionId: String?
    @Published public var isGeneratingHypo: Bool = false
    @Published public var errorMessage: String?
    @Published public var selectedTab: MobileWorkspaceTab = .home
    @Published public var showJSONImporter: Bool = false
    @Published public var showPDFImporter: Bool = false
    @Published public var showCourtFormSearchSheet: Bool = false
    @Published public var showCourtFormFileImporter: Bool = false
    @Published public var workspacePolicy: CoursePolicyMode
    @Published public var backdropStyle: ChambersBackdropStyle
    public let voice: SterlingVoiceClient
    public let courtFormsStore: CourtFormsPracticeStore
    public let ethicsRulesStore: EthicsRulesStore

    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let configKey = "charles_pro_endpoint_config_v1"
    private static let workspacePolicyKey = "charles_pro_workspace_policy_v1"
    private static let backdropStyleKey = "chambers_backdrop_style_v1"
    private static let activeConversationKey = "chambers_active_earl_conversation_v1"
    private let requestLoader: RequestLoader
    private let hubRequestLoader: RequestLoader
    private let streamLoader: HubStreamLoader
    private var chatTask: Task<Void, Never>?
    private var chatOperationID: UUID?
    private var streamingMessageID: UUID?
    private var uploadTask: Task<Void, Never>?
    private var lastStreamCheckpoint = Date.distantPast
    private let customSessionsDirectory: URL?
    private let userDefaults: UserDefaults

    public var selectedRecord: DeferredLearningRecord? {
        records.first(where: { $0.recordId == selectedRecordId })
    }

    public var selectedGuidedBrief: GuidedCaseBrief? {
        guidedBriefs.first(where: { $0.id == selectedGuidedBriefId })
    }

    public var hasConfiguredRemoteHost: Bool {
        config.activeInferenceTarget != nil
    }

    /// Resolves which Case Desk opinion or saved analysis Ask Sterling is currently grounded in.
    public var resolvedAskGuidedBrief: GuidedCaseBrief? {
        guard includeActiveCaseContext else { return nil }
        switch askContextTarget {
        case .activeCaseDesk:
            return selectedGuidedBrief
        case .guidedBrief(let id):
            return guidedBriefs.first(where: { $0.id == id })
        case .legacyRecord, .none:
            return nil
        }
    }

    public var resolvedAskLegacyRecord: DeferredLearningRecord? {
        guard includeActiveCaseContext else { return nil }
        switch askContextTarget {
        case .activeCaseDesk:
            return selectedGuidedBrief == nil ? selectedRecord : nil
        case .legacyRecord(let id):
            return records.first(where: { $0.recordId == id })
        case .guidedBrief, .none:
            return nil
        }
    }

    public var resolvedAskContextLabel: String {
        if let brief = resolvedAskGuidedBrief {
            return brief.document.title
        }
        if let rec = resolvedAskLegacyRecord {
            return rec.sourceTitle
        }
        return "General Legal Study"
    }

    public var directAskPolicyDecision: CoursePolicyDecision {
        if let brief = resolvedAskGuidedBrief {
            return CoursePolicyGate.evaluate(
                action: .directAsk,
                activeRecordPolicyRaw: brief.policyMode,
                workspacePolicy: workspacePolicy,
                isCaseAssociated: true,
                contextLabel: brief.document.title
            )
        }
        let rec = resolvedAskLegacyRecord
        return CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: rec?.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: rec != nil,
            contextLabel: rec?.sourceTitle
        )
    }

    public var challengePolicyDecision: CoursePolicyDecision {
        CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: selectedRecord?.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: selectedRecord != nil,
            contextLabel: selectedRecord?.sourceTitle
        )
    }

    public var hypotheticalPolicyDecision: CoursePolicyDecision {
        CoursePolicyGate.evaluate(
            action: .hypotheticalGeneration,
            activeRecordPolicyRaw: selectedRecord?.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: selectedRecord != nil,
            contextLabel: selectedRecord?.sourceTitle
        )
    }

    public func sterlingBreakdownPolicyDecision(for brief: GuidedCaseBrief) -> CoursePolicyDecision {
        CoursePolicyGate.evaluate(
            action: .caseAnalysis,
            activeRecordPolicyRaw: brief.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: brief.document.title
        )
    }

    public init(
        requestLoader: RequestLoader? = nil,
        streamLoader: HubStreamLoader? = nil,
        sessionsDirectory: URL? = nil,
        initialConfig: CharlesProEndpointConfig? = nil,
        initialWorkspacePolicy: CoursePolicyMode? = nil,
        initialVoiceConfig: SterlingVoiceConfig? = nil,
        voiceAudioHandler: SterlingVoiceClient.AudioPlaybackHandler? = nil,
        userDefaults: UserDefaults = .standard
    ) {
        self.requestLoader = requestLoader ?? { try await URLSession.shared.data(for: $0) }
        self.hubRequestLoader = requestLoader ?? { try await OmenHubTransport.data(for: $0) }
        if let streamLoader {
            self.streamLoader = streamLoader
        } else if let requestLoader {
            // Buffered injection is for deterministic existing fixtures only.
            // App traffic uses URLSession.AsyncBytes in OmenHubTransport.stream.
            self.streamLoader = { request, update in
                let (data, response) = try await requestLoader(request)
                try OmenHubTransport.check(response, data: data)
                let reply = try HubSSEDecoder.buffered(data)
                await update(reply)
                return reply
            }
        } else {
            self.streamLoader = { try await OmenHubTransport.stream($0, update: $1) }
        }
        self.customSessionsDirectory = sessionsDirectory
        self.userDefaults = userDefaults
        if let initialWorkspacePolicy {
            self.workspacePolicy = initialWorkspacePolicy
        } else if sessionsDirectory == nil,
                  let raw = userDefaults.string(forKey: Self.workspacePolicyKey) {
            self.workspacePolicy = CoursePolicyMode.parse(raw, fallback: .studyOnly)
        } else {
            self.workspacePolicy = .studyOnly
        }
        if let initialConfig {
            self.config = initialConfig
        } else if let data = userDefaults.data(forKey: Self.configKey),
                  var decoded = try? JSONDecoder().decode(CharlesProEndpointConfig.self, from: data) {
            if sessionsDirectory == nil {
                if let keychainToken = ChambersKeychain.read(.inferenceBearerToken), !keychainToken.isEmpty {
                    decoded.bearerToken = keychainToken
                } else if !decoded.bearerToken.isEmpty {
                    // One-time migration from plaintext UserDefaults to Keychain.
                    let migrated = Self.sanitizedBearerToken(decoded.bearerToken)
                    if !migrated.isEmpty {
                        _ = ChambersKeychain.save(migrated, for: .inferenceBearerToken)
                    }
                    decoded.bearerToken = migrated
                    var scrubbed = decoded
                    scrubbed.bearerToken = ""
                    if let scrubbedData = try? JSONEncoder().encode(scrubbed) {
                        userDefaults.set(scrubbedData, forKey: Self.configKey)
                    }
                }
            }
            self.config = decoded
        } else {
            var fresh = CharlesProEndpointConfig()
            if sessionsDirectory == nil,
               let keychainToken = ChambersKeychain.read(.inferenceBearerToken) {
                fresh.bearerToken = keychainToken
            }
            self.config = fresh
        }
        if let rawStyle = userDefaults.string(forKey: Self.backdropStyleKey) {
            self.backdropStyle = ChambersBackdropStyle.fromStored(rawStyle)
        } else {
            self.backdropStyle = .cobaltSkyline
        }
        self.voice = SterlingVoiceClient(
            requestLoader: hubRequestLoader,
            initialConfig: initialVoiceConfig,
            persistToDefaults: sessionsDirectory == nil,
            audioPlaybackHandler: voiceAudioHandler
        )
        self.courtFormsStore = CourtFormsPracticeStore(
            baseDirectory: sessionsDirectory?.appendingPathComponent("CourtForms", isDirectory: true)
        )
        self.ethicsRulesStore = EthicsRulesStore(
            baseDirectory: sessionsDirectory?.appendingPathComponent("EthicsRules", isDirectory: true)
        )
        loadLocalSessions()
        loadGuidedBriefs()
        loadConversations()
        loadSavedSchedule()
    }

    public func speakWithSterling(
        _ text: String,
        sourceID: String? = nil,
        policy: CoursePolicyMode? = nil,
        contextLabel: String? = nil
    ) async {
        let resolvedPolicy = policy ?? selectedRecord?.resolvedPolicyMode ?? workspacePolicy
        await voice.speak(
            text,
            sourceID: sourceID,
            activePolicy: resolvedPolicy,
            contextLabel: contextLabel
        )
    }

    public func stopSterlingVoice() {
        voice.stop()
    }

    public func setBackdropStyle(_ style: ChambersBackdropStyle) {
        backdropStyle = style
        UserDefaults.standard.set(style.rawValue, forKey: Self.backdropStyleKey)
    }

    public func setWorkspacePolicy(_ policy: CoursePolicyMode) {
        if policy == .strictNoAI { cancelDirectAsk(); cancelDocumentUpload(); voice.stop() }
        workspacePolicy = policy
        UserDefaults.standard.set(policy.rawValue, forKey: Self.workspacePolicyKey)
        statusMessage = "Workspace policy set to \(policy.label)."
    }

    public func updateRecordPolicy(_ policy: CoursePolicyMode, for recordId: String) {
        guard let idx = records.firstIndex(where: { $0.recordId == recordId }) else { return }
        records[idx].policyMode = policy.rawValue
        persistRecord(records[idx])
        statusMessage = "Case policy set to \(policy.label)."
    }

    public static func normalizedBaseURLString(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "https://\(trimmed)"
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        let knownSuffixes = [
            "/v1/chat/completions",
            "/v1/models",
            "/v1",
            "/api/chat/completions",
            "/api/models",
            "/api",
            "/openai/chat/completions",
            "/openai/models",
            "/openai",
        ]
        for suffix in knownSuffixes where trimmed.lowercased().hasSuffix(suffix) {
            trimmed = String(trimmed.dropLast(suffix.count))
            break
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    public static func preferredAPIStyle(forRawURLString raw: String) -> InferenceAPIStyle {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if trimmed.contains("blessedbook3.taildf04a1.ts.net") || trimmed.contains("/greystone-router")
            || trimmed.hasSuffix("/api/chat/completions")
            || trimmed.hasSuffix("/api/models")
            || trimmed.hasSuffix("/api") {
            return .openWebUI
        }
        return .openAICompatible
    }

    public static func modelsEndpointURL(
        from baseURLString: String,
        style: InferenceAPIStyle = .openAICompatible
    ) -> URL? {
        let base = normalizedBaseURLString(baseURLString)
        guard !base.isEmpty else { return nil }
        switch style {
        case .openAICompatible:
            return URL(string: "\(base)/v1/models")
        case .openWebUI:
            return URL(string: "\(base)/api/models")
        }
    }

    public static func chatCompletionsEndpointURL(
        from baseURLString: String,
        style: InferenceAPIStyle = .openAICompatible
    ) -> URL? {
        let base = normalizedBaseURLString(baseURLString)
        guard !base.isEmpty else { return nil }
        switch style {
        case .openAICompatible:
            return URL(string: "\(base)/v1/chat/completions")
        case .openWebUI:
            return URL(string: "\(base)/api/chat/completions")
        }
    }

    public static func shortModelLabel(_ modelId: String) -> String {
        let trimmed = modelId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "unknown" }
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/").map(String.init)
            if let modelsIdx = parts.firstIndex(where: { $0.hasPrefix("models--") }) {
                return parts[modelsIdx]
                    .replacingOccurrences(of: "models--", with: "")
                    .replacingOccurrences(of: "--", with: "/")
            }
            if let last = parts.last, !last.isEmpty {
                return last
            }
        }
        return trimmed
    }

    public static func sanitizedBearerToken(_ raw: String) -> String {
        var token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if (token.hasPrefix("\"") && token.hasSuffix("\"")) || (token.hasPrefix("'") && token.hasSuffix("'")),
           token.count >= 2 {
            token = String(token.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if token.lowercased().hasPrefix("bearer ") {
            token = String(token.dropFirst("bearer ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return token
    }

    public func saveConfig() {
        config.omenURL = config.omenURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.primaryURL = config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.fallbackURL = config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.bearerToken = Self.sanitizedBearerToken(config.bearerToken)

        var persistedConfig = config
        if customSessionsDirectory == nil {
            _ = ChambersKeychain.save(config.bearerToken, for: .inferenceBearerToken)
            persistedConfig.bearerToken = ""
        }
        if let data = try? JSONEncoder().encode(persistedConfig) {
            userDefaults.set(data, forKey: Self.configKey)
            statusMessage = "Saved \(config.selectedBackend.label) settings."
            connectionStatus = "Saved locally (\(config.selectedBackend.label))."
        }
    }

    /// Verifies BOTH model discovery (/v1/models or Open WebUI /api/models) and a live
    /// generation probe (/v1/chat/completions or Open WebUI /api/chat/completions)
    /// against ONLY the selected inference backend.
    public func testConnection() async {
        saveConfig()
        guard let target = config.activeInferenceTarget else {
            connectionStatus = "Enter your \(config.selectedBackend.label) HTTPS URL first."
            return
        }

        isTestingConnection = true
        defer { isTestingConnection = false }

        let resolved: (style: InferenceAPIStyle, modelID: String)
        do {
            resolved = try await resolveInferenceBackend(
                baseURLString: target.url,
                preferredModel: target.model,
                token: config.bearerToken
            )
        } catch {
            connectionStatus = "\(target.label): Unavailable — \(error.localizedDescription)"
            return
        }

        let shortModel = Self.shortModelLabel(resolved.modelID)
        do {
            let probeReply = try await sendChatCompletionsRequest(
                baseURLString: target.url,
                style: resolved.style,
                model: resolved.modelID,
                token: config.bearerToken,
                systemPrompt: "Respond concisely.",
                userPrompt: "Reply with OK.",
                maxTokens: resolved.modelID == "earl-deep" ? 16384 : 1024,
                timeoutInterval: 30
            )
            if probeReply.isEmpty {
                connectionStatus = "\(target.label): Models reachable (\(shortModel)), but generation returned empty output."
            } else {
                connectionStatus = "\(target.label): Live generation verified (\(shortModel))"
            }
        } catch {
            connectionStatus = "\(target.label): Models reachable (\(shortModel)), but generation failed — \(error.localizedDescription)"
        }
    }

    // MARK: - Guided Case Briefs Vault & New Opinion PDF Flow (Build 4)

    private var sessionsDirectory: URL {
        if let customSessionsDirectory {
            try? FileManager.default.createDirectory(at: customSessionsDirectory, withIntermediateDirectories: true)
            return customSessionsDirectory
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("CharlesProSessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public var guidedBriefStore: GuidedBriefLocalStore {
        GuidedBriefLocalStore(rootDirectory: sessionsDirectory.appendingPathComponent("GuidedVault", isDirectory: true))
    }

    public func pdfURL(for brief: GuidedCaseBrief) -> URL {
        guidedBriefStore.pdfURL(for: brief)
    }

    public func loadGuidedBriefs() {
        do {
            let loaded = try guidedBriefStore.loadAllBriefs()
            guidedBriefs = loaded
            if selectedGuidedBriefId == nil || !loaded.contains(where: { $0.id == selectedGuidedBriefId }) {
                selectedGuidedBriefId = loaded.first?.id
            }
        } catch {
            errorMessage = "Could not load opinion library: \(error.localizedDescription)"
        }
    }

    /// Direct "New Opinion PDF" import: always creates a fresh GuidedCaseBrief record from any valid PDF
    /// (fixes the old existing-record SHA-256 "Attach Opinion doesn't match" dead end).
    @discardableResult
    public func importNewOpinionPDF(from url: URL, subjectTag: String = "") -> GuidedCaseBrief? {
        do {
            let brief = try guidedBriefStore.importPDF(
                from: url,
                subjectTag: subjectTag,
                policyMode: workspacePolicy
            )
            loadGuidedBriefs()
            selectedGuidedBriefId = brief.id
            sterlingBreakdownStatus = nil
            sterlingBreakdownError = nil
            errorMessage = nil
            statusMessage = "Opened \(brief.document.title) in Case Desk."
            return brief
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = "Could not import opinion PDF."
            return nil
        }
    }

    public func saveGuidedBrief(_ brief: GuidedCaseBrief) {
        do {
            try guidedBriefStore.save(brief)
            if let idx = guidedBriefs.firstIndex(where: { $0.id == brief.id }) {
                guidedBriefs[idx] = brief
            } else {
                guidedBriefs.insert(brief, at: 0)
            }
        } catch {
            errorMessage = "Could not save brief: \(error.localizedDescription)"
        }
    }

    public func deleteGuidedBrief(_ brief: GuidedCaseBrief) {
        do {
            try guidedBriefStore.delete(brief)
            guidedBriefs.removeAll { $0.id == brief.id }
            if selectedGuidedBriefId == brief.id {
                selectedGuidedBriefId = guidedBriefs.first?.id
            }
            statusMessage = "Removed \(brief.document.title)."
        } catch {
            errorMessage = "Could not remove brief: \(error.localizedDescription)"
        }
    }

    /// Sterling Bridge: breaks down a newly imported opinion PDF on the fly from page-indexed chunks,
    /// deterministically verifies every cited quote, and flags dissents, footnotes, page mismatches,
    /// and unverified spans for human review. Strictly blocked under `STRICT_NO_AI` (zero HTTP requests).
    public func runSterlingBreakdown(for briefId: UUID) async {
        guard let idx = guidedBriefs.firstIndex(where: { $0.id == briefId }) else { return }
        let brief = guidedBriefs[idx]

        let decision = sterlingBreakdownPolicyDecision(for: brief)
        guard decision.isAllowed else {
            sterlingBreakdownError = decision.blockedMessage
            sterlingBreakdownStatus = "Blocked by Strict No AI policy."
            return
        }

        guard let target = config.activeInferenceTarget else {
            sterlingBreakdownError = "Offline mode: configure your \(config.selectedBackend.label) HTTPS URL in Settings to ask Earl Grey to break down this opinion."
            sterlingBreakdownStatus = "No AI host connected."
            return
        }

        let pdfURL = guidedBriefStore.pdfURL(for: brief)
        let chunks = PDFChunkExtractor.extractBalancedChunks(from: pdfURL, maxTotalChunks: 16)
        guard !chunks.isEmpty else {
            sterlingBreakdownError = "No selectable text found in this PDF. Brief manually or run OCR before asking Earl Grey."
            sterlingBreakdownStatus = "No selectable text."
            return
        }

        isBreakingDownOpinion = true
        sterlingBreakdownError = nil
        sterlingBreakdownStatus = "Earl Grey is reading \(chunks.count) key sections via \(target.label)..."

        let prompt = SterlingChunkVerifier.buildPrompt(
            caseTitle: brief.document.title,
            chunks: chunks
        )

        do {
            let raw = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: prompt.system,
                userPrompt: prompt.user,
                maxTokens: 2800,
                timeoutInterval: 180
            )
            let verified = SterlingChunkVerifier.verify(
                rawResponse: raw,
                chunks: chunks,
                engineLabel: target.label,
                hasSelectableTextLayer: brief.document.hasSelectableTextLayer
            )
            if let currentIdx = guidedBriefs.firstIndex(where: { $0.id == briefId }) {
                guidedBriefs[currentIdx].sterlingBreakdown = verified
                guidedBriefs[currentIdx].updatedAt = Date()
                saveGuidedBrief(guidedBriefs[currentIdx])
            }
            isBreakingDownOpinion = false
            sterlingBreakdownStatus = "Analysis ready via \(target.label)."
        } catch {
            isBreakingDownOpinion = false
            sterlingBreakdownError = "\(target.label) unavailable: \(error.localizedDescription). Your PDF and saved notes remain intact offline."
            sterlingBreakdownStatus = "Breakdown unavailable."
        }
    }

    // MARK: - Legacy Saved Sessions (Settings -> Advanced)

    public func loadLocalSessions() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: sessionsDirectory, includingPropertiesForKeys: nil) else {
            return
        }
        let decoder = JSONDecoder()
        var loaded: [DeferredLearningRecord] = []
        for file in files where file.pathExtension.lowercased() == "json" {
            if let data = try? Data(contentsOf: file),
               let rec = try? decoder.decode(DeferredLearningRecord.self, from: data) {
                loaded.append(rec)
            }
        }
        loaded.sort { $0.createdAt > $1.createdAt }
        self.records = loaded
        if selectedRecordId == nil || !loaded.contains(where: { $0.recordId == selectedRecordId }) {
            self.selectedRecordId = loaded.first?.recordId
        }
    }

    public func importSessionJSON(from url: URL) {
        importSessionJSONs(from: [url])
    }

    public func importSessionJSONs(from urls: [URL]) {
        guard !urls.isEmpty else { return }
        var importedCount = 0
        var lastImportedRecord: DeferredLearningRecord?
        var lastError: String?

        for url in urls {
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let rec = try JSONDecoder().decode(DeferredLearningRecord.self, from: data)
                let dest = sessionsDirectory.appendingPathComponent("\(rec.recordId).json")
                try data.write(to: dest, options: .atomic)
                importedCount += 1
                lastImportedRecord = rec
            } catch {
                lastError = "\(url.lastPathComponent): \(error.localizedDescription)"
            }
        }

        loadLocalSessions()
        if let last = lastImportedRecord {
            selectedRecordId = last.recordId
            statusMessage = importedCount == 1
                ? "Imported \(last.sourceTitle) for offline study."
                : "Imported \(importedCount) briefs for offline study."
            errorMessage = lastError
        } else if let lastError {
            errorMessage = "Could not import legacy session: \(lastError)"
        }
    }

    public func updateStudentNotes(_ notes: String, for recordId: String) {
        guard let idx = records.firstIndex(where: { $0.recordId == recordId }) else { return }
        records[idx].studentNotes = notes
        persistRecord(records[idx])
        statusMessage = "Notes saved."
    }

    public func archiveAllSessions() {
        let fm = FileManager.default
        let archiveDir = sessionsDirectory.appendingPathComponent("archived", isDirectory: true)
        try? fm.createDirectory(at: archiveDir, withIntermediateDirectories: true)
        if let files = try? fm.contentsOfDirectory(at: sessionsDirectory, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension.lowercased() == "json" {
                let dst = archiveDir.appendingPathComponent(f.lastPathComponent)
                try? fm.removeItem(at: dst)
                try? fm.moveItem(at: f, to: dst)
            }
        }
        records = []
        selectedRecordId = nil
        statusMessage = "Saved sessions archived."
    }

    private func persistRecord(_ rec: DeferredLearningRecord) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(rec) {
            let dest = sessionsDirectory.appendingPathComponent("\(rec.recordId).json")
            try? data.write(to: dest, options: .atomic)
        }
    }

    public func copySelectedAnalysisForPages() {
        guard let rec = selectedRecord else { return }
        var lines: [String] = []
        lines.append(rec.sourceTitle)
        lines.append("Subject: \(rec.courseName.isEmpty ? "General Study" : rec.courseName) | Engine: \(rec.analysis.engineUsed)")
        lines.append("")
        if let notes = rec.studentNotes, !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("YOUR INTERPRETATION & NOTES")
            lines.append(notes)
            lines.append("")
        }
        lines.append("CASE BRIEF (IRAC)")
        for key in ["facts", "issue", "rule", "application", "conclusion"] {
            if let text = rec.analysis.irac[key], !text.isEmpty {
                lines.append("\(key.uppercased()):")
                lines.append(text)
                lines.append("")
            }
        }
        let unverified = rec.verification.citationResults.filter { !$0.verified }
        if !unverified.isEmpty {
            lines.append("DIRECT READING CHECK — WHERE TO LOOK IN THE PDF")
            for cite in unverified {
                lines.append("• p. \(cite.claimedPage) (\(cite.claimedSpeaker)): Read directly to confirm — \"\(cite.quote)\"")
            }
        }
        let text = lines.joined(separator: "\n")
        #if canImport(UIKit) && !os(watchOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        statusMessage = "Copied clean brief for Pages."
    }

    // MARK: - Interactive Socratic Challenge (Live Sterling Critique + Offline Fallback + Fresh Hypos)

    public func submitChallengeAnswer(for question: SocraticQuestionDTO) async {
        guard let recIdx = records.firstIndex(where: { $0.recordId == selectedRecordId }) else { return }
        let rec = records[recIdx]
        let decision = CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: rec.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: rec.sourceTitle
        )
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Blocked by Strict No AI policy."
            return
        }
        let answer = (challengeDrafts[question.questionId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return }

        busyQuestionId = question.questionId
        errorMessage = nil
        statusMessage = "Earl Grey is evaluating your cold-call response..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")

        let systemPrompt = """
        You are Earl Grey, a steady, rigorous, British-voiced law tutor conducting a Socratic cold call inside Chambers. \
        Evaluate the student's response strictly against the supplied case brief. Never invent outside holdings. \
        Format your critique cleanly in three short labeled parts:
        **What You Nailed:** (1-2 sentences)
        **What to Sharpen:** (1-2 sentences pointing out any missed element, distinction, or page anchor)
        **Follow-Up Probe:** (one concise follow-up Socratic question)
        """

        let userPrompt = """
        CASE: \(rec.sourceTitle)
        \(iracBlock)

        SOCRATIC QUESTION [\(question.stage) | p. \(question.anchorPage)]:
        \(question.prompt)

        MODEL GUIDANCE:
        \(question.modelGuidance)

        STUDENT'S COLD-CALL ANSWER:
        \(answer)
        """

        var critiqueText: String?
        var verdict = "LIVE_EVALUATED"

        if let target = config.activeInferenceTarget {
            if let reply = try? await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            ) {
                critiqueText = reply
                statusMessage = "Evaluated via \(target.label)."
            }
        }

        let lowered = answer.lowercased()
        let matched = question.expectedConcepts.filter { lowered.contains($0.lowercased()) }
        let missed = question.expectedConcepts.filter { !lowered.contains($0.lowercased()) }
        let coverage = question.expectedConcepts.isEmpty
            ? 0.0
            : (Double(matched.count) / Double(question.expectedConcepts.count))

        if critiqueText == nil {
            verdict = coverage >= 0.5 ? "SOLID_FOUNDATION" : "NEEDS_SHARPENING"
            let hitLine = matched.isEmpty ? "none of the core keywords yet" : matched.joined(separator: ", ")
            let missLine = missed.isEmpty ? "all core hooks covered" : missed.prefix(4).joined(separator: ", ")
            critiqueText = """
            *(Offline check — connect your host in Settings for live Sterling feedback)*
            **Concepts Matched:** \(hitLine)
            **Check Next (p. \(question.anchorPage)):** \(missLine)
            **Guidance:** \(question.modelGuidance)
            """
            statusMessage = "Evaluated offline."
        }

        let finalFeedback = critiqueText ?? ""
        challengeFeedback[question.questionId] = finalFeedback

        let evalDTO = SocraticEvaluationDTO(
            questionId: question.questionId,
            stage: question.stage,
            verdict: verdict,
            conceptCoverage: coverage,
            matchedConcepts: matched,
            missedConcepts: missed,
            anchorPage: question.anchorPage,
            anchorSection: question.anchorSection,
            feedback: finalFeedback,
            modelGuidance: question.modelGuidance
        )
        let entry = SocraticHistoryEntry(
            timestamp: ISO8601DateFormatter().string(from: Date()),
            questionId: question.questionId,
            stage: question.stage,
            studentAnswer: answer,
            evaluation: evalDTO
        )
        records[recIdx].socraticHistory.append(entry)
        persistRecord(records[recIdx])
        busyQuestionId = nil
    }

    public func generateFreshHypothetical() async {
        guard let recIdx = records.firstIndex(where: { $0.recordId == selectedRecordId }) else { return }
        let rec = records[recIdx]
        let decision = CoursePolicyGate.evaluate(
            action: .hypotheticalGeneration,
            activeRecordPolicyRaw: rec.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: rec.sourceTitle
        )
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Blocked by Strict No AI policy."
            return
        }

        guard let target = config.activeInferenceTarget else {
            errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings first to generate fresh hypotheticals."
            return
        }

        isGeneratingHypo = true
        errorMessage = nil
        statusMessage = "Earl Grey is crafting a fresh hypothetical..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")
        let existingPrompts = rec.teachingSession.socraticQuestions
            .map { "- \($0.prompt)" }
            .joined(separator: "\n")
        let defaultPage = rec.teachingSession.socraticQuestions.first?.anchorPage ?? 1
        let defaultSection = rec.teachingSession.socraticQuestions.first?.anchorSection ?? "OPINION"

        let systemPrompt = """
        You are Earl Grey, a rigorous law professor writing a brand-new, exam-grade cold-call hypothetical \
        strictly testing the legal rule from the supplied case. Do NOT repeat any existing question. \
        Return ONLY valid JSON with keys:
        {"prompt": "...", "expected_concepts": ["...", "...", "..."], "anchor_page": \(defaultPage), "model_guidance": "..."}
        """
        let userPrompt = """
        CASE: \(rec.sourceTitle)
        \(iracBlock)

        EXISTING QUESTIONS (DO NOT REPEAT):
        \(existingPrompts)
        """

        do {
            let raw = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
            let parsed = parseGeneratedHypothetical(
                raw: raw,
                defaultPage: defaultPage,
                defaultSection: defaultSection
            )
            records[recIdx].teachingSession.socraticQuestions.append(parsed)
            persistRecord(records[recIdx])
            isGeneratingHypo = false
            statusMessage = "Added a new hypothetical via \(target.label)."
        } catch {
            isGeneratingHypo = false
            errorMessage = "\(target.label) unavailable: \(error.localizedDescription)"
            statusMessage = "Could not generate hypothetical."
        }
    }

    private func parseGeneratedHypothetical(
        raw: String,
        defaultPage: Int,
        defaultSection: String
    ) -> SocraticQuestionDTO {
        let qid = "Q_HYPO_\(Int(Date().timeIntervalSince1970))"
        if let start = raw.firstIndex(of: "{"),
           let end = raw.lastIndex(of: "}"),
           start < end,
           let data = String(raw[start...end]).data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let prompt = obj["prompt"] as? String,
           !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let concepts = (obj["expected_concepts"] as? [String]) ?? ["rule", "facts", "holding"]
            let page = (obj["anchor_page"] as? Int) ?? defaultPage
            let guidance = (obj["model_guidance"] as? String)
                ?? "Apply the controlling rule from p. \(page) directly to the altered facts and distinguish any counterargument."
            return SocraticQuestionDTO(
                questionId: qid,
                stage: "LIVE HYPO",
                prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines),
                expectedConcepts: concepts,
                anchorPage: page,
                anchorSection: defaultSection,
                modelGuidance: guidance.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return SocraticQuestionDTO(
            questionId: qid,
            stage: "LIVE HYPO",
            prompt: raw.trimmingCharacters(in: .whitespacesAndNewlines),
            expectedConcepts: ["rule", "facts", "holding"],
            anchorPage: defaultPage,
            anchorSection: defaultSection,
            modelGuidance: "Test each element of the court's holding against the changed facts and address the strongest counterargument."
        )
    }

    // MARK: - Ask Earl Grey (Persistent Conversations, Multimodal & Public Reporter Grounding)

    private var conversationsDirectory: URL {
        let dir = sessionsDirectory.appendingPathComponent("EarlConversations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var scheduleFileURL: URL {
        sessionsDirectory.appendingPathComponent("AcademicSchedule.json")
    }

    public func loadConversations() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(
            at: conversationsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).filter({ $0.pathExtension.lowercased() == "json" }) else {
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var loaded: [EarlConversationThread] = []
        for url in urls {
            if let data = try? Data(contentsOf: url),
               var thread = try? decoder.decode(EarlConversationThread.self, from: data) {
                // A process exit can interrupt a checkpointed stream. Keep its
                // content readable without leaving a permanent spinner on relaunch.
                for index in thread.messages.indices where thread.messages[index].completionState == "streaming" {
                    thread.messages[index].completionState = "stopped"
                }
                loaded.append(thread)
            }
        }
        loaded.sort { $0.updatedAt > $1.updatedAt }
        conversations = loaded

        if let rawId = userDefaults.string(forKey: Self.activeConversationKey),
           let savedId = UUID(uuidString: rawId),
           let active = loaded.first(where: { $0.id == savedId }) {
            activeConversationId = active.id
            directMessages = active.messages
        } else if let latest = loaded.first {
            activeConversationId = latest.id
            directMessages = latest.messages
        }
    }

    private func persistActiveConversation(firstPromptHint: String? = nil) {
        let now = Date()
        let threadID = activeConversationId ?? UUID()
        var thread: EarlConversationThread
        if let idx = conversations.firstIndex(where: { $0.id == threadID }) {
            thread = conversations[idx]
            thread.messages = directMessages
            thread.updatedAt = now
            thread.contextLabel = resolvedAskContextLabel
            if thread.title == "New Conversation", let hint = firstPromptHint, !hint.isEmpty {
                thread.title = Self.deriveConversationTitle(from: hint)
            }
            conversations[idx] = thread
        } else {
            let title = firstPromptHint.map { Self.deriveConversationTitle(from: $0) } ?? "New Conversation"
            thread = EarlConversationThread(
                id: threadID,
                title: title,
                contextLabel: resolvedAskContextLabel,
                createdAt: now,
                updatedAt: now,
                messages: directMessages
            )
            conversations.insert(thread, at: 0)
        }
        conversations.sort { $0.updatedAt > $1.updatedAt }
        activeConversationId = thread.id
        userDefaults.set(thread.id.uuidString, forKey: Self.activeConversationKey)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let fileURL = conversationsDirectory.appendingPathComponent("\(thread.id.uuidString).json")
        if let data = try? encoder.encode(thread) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private static func deriveConversationTitle(from prompt: String) -> String {
        let cleaned = prompt.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        if cleaned.count <= 44 { return cleaned }
        return String(cleaned.prefix(41)) + "..."
    }

    public func startNewConversation() {
        cancelDirectAsk()
        cancelDocumentUpload()
        clearAttachedImage()
        pendingDocuments = []
        activeConversationId = nil
        directMessages = []
        userDefaults.removeObject(forKey: Self.activeConversationKey)
        errorMessage = nil
        statusMessage = "Started a new conversation with Earl Grey."
    }

    public func selectConversation(_ id: UUID) {
        cancelDirectAsk()
        cancelDocumentUpload()
        clearAttachedImage()
        pendingDocuments = []
        guard let thread = conversations.first(where: { $0.id == id }) else { return }
        activeConversationId = thread.id
        directMessages = thread.messages
        userDefaults.set(thread.id.uuidString, forKey: Self.activeConversationKey)
        errorMessage = nil
        statusMessage = "Opened “\(thread.title)”."
    }

    public func deleteConversation(_ id: UUID) {
        if activeConversationId == id { cancelDirectAsk() }
        conversations.removeAll { $0.id == id }
        let fileURL = conversationsDirectory.appendingPathComponent("\(id.uuidString).json")
        try? FileManager.default.removeItem(at: fileURL)
        if activeConversationId == id {
            if let next = conversations.first {
                selectConversation(next.id)
            } else {
                startNewConversation()
            }
        }
    }

    public func attachImage(_ data: Data, label: String = "Attached Image") {
        guard data.count <= 12_000_000, Self.imageMIMEType(data) != nil else {
            errorMessage = "Choose a JPEG, PNG, GIF, or WebP image up to 12 MB."
            return
        }
        pendingAttachmentImageData = data
        pendingAttachmentLabel = label
    }

    public func clearAttachedImage() {
        pendingAttachmentImageData = nil
        pendingAttachmentLabel = nil
    }

    public func searchPublicCaseLaw(query: String) async {
        caseLawError = nil
        isSearchingCaseLaw = true
        defer { isSearchingCaseLaw = false }

        do {
            let results = try await PublicReporterClient.searchPublicCases(
                query: query,
                requestLoader: requestLoader
            )
            caseLawSearchResults = results
            caseLawStatus = results.isEmpty
                ? "No direct archive match—try the Public Legal Browser tab."
                : "Found \(results.count) public \(results.count == 1 ? "opinion" : "opinions")."
        } catch {
            caseLawError = error.localizedDescription
            caseLawStatus = nil
        }
    }

    @discardableResult
    public func importPublicCaseLawResult(
        _ result: PublicCaseSearchResult,
        subjectTag: String = ""
    ) async -> GuidedCaseBrief? {
        caseLawError = nil
        isImportingCaseLaw = true
        defer { isImportingCaseLaw = false }

        do {
            caseLawStatus = "Retrieving \(result.caseName)..."
            let fetched = try await PublicReporterClient.fetchOpinionPDFData(
                for: result,
                requestLoader: requestLoader
            )
            let doc = fetched.document
            let resolvedTitle = doc?.caseName ?? result.caseName
            let resolvedCitation = doc?.citation ?? result.citation
            let resolvedCourt = doc?.court ?? result.court
            let resolvedDate = doc?.decisionDate ?? result.dateFiled
            let resolvedURL = doc?.sourceURL ?? result.sourceURL
            let safeSlug = resolvedTitle
                .replacingOccurrences(of: " ", with: "_")
                .replacingOccurrences(of: "/", with: "-")

            let imported = try guidedBriefStore.importPDFData(
                fetched.pdfData,
                title: resolvedTitle,
                originalFileName: "\(safeSlug).pdf",
                subjectTag: subjectTag,
                policyMode: workspacePolicy,
                citation: resolvedCitation,
                courtName: resolvedCourt,
                decisionDate: resolvedDate,
                sourceURL: resolvedURL,
                sourceOrigin: result.source.rawValue
            )
            loadGuidedBriefs()
            selectedGuidedBriefId = imported.id
            selectedRecordId = nil
            caseLawStatus = "Imported “\(imported.document.title)” into Case Desk."
            return imported
        } catch {
            caseLawError = error.localizedDescription
            caseLawStatus = nil
            return nil
        }
    }

    @discardableResult
    public func importCapturedWebOpinionPDF(
        _ pdfData: Data,
        title: String,
        sourceURL: String,
        subjectTag: String = ""
    ) -> GuidedCaseBrief? {
        caseLawError = nil
        do {
            let safeSlug = title
                .replacingOccurrences(of: " ", with: "_")
                .replacingOccurrences(of: "/", with: "-")
            let imported = try guidedBriefStore.importPDFData(
                pdfData,
                title: title,
                originalFileName: "\(safeSlug).pdf",
                subjectTag: subjectTag,
                policyMode: workspacePolicy,
                sourceURL: sourceURL,
                sourceOrigin: PublicReporterSource.webCapture.rawValue
            )
            loadGuidedBriefs()
            selectedGuidedBriefId = imported.id
            selectedRecordId = nil
            caseLawStatus = "Imported “\(imported.document.title)” from browser into Case Desk."
            return imported
        } catch {
            caseLawError = error.localizedDescription
            return nil
        }
    }

    public func loadSavedSchedule() {
        guard let data = try? Data(contentsOf: scheduleFileURL) else { return }
        let decoder = JSONDecoder()
        if let decoded = try? decoder.decode([AcademicScheduleCourse].self, from: data) {
            savedScheduleCourses = decoded
        }
    }

    public func saveApprovedSchedule(_ courses: [AcademicScheduleCourse]) {
        savedScheduleCourses = courses.filter { !$0.courseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        pendingScheduleReviewCourses = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(savedScheduleCourses) {
            try? data.write(to: scheduleFileURL, options: .atomic)
        }
        scheduleStatus = "Saved \(savedScheduleCourses.count) approved \(savedScheduleCourses.count == 1 ? "course" : "courses") to your academic schedule."
    }

    public func extractScheduleFromAttachedImage() async {
        guard let imageData = pendingAttachmentImageData else { return }
        let decision = directAskPolicyDecision
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Blocked by Strict No AI policy."
            return
        }
        guard let target = config.activeInferenceTarget else {
            errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings."
            return
        }

        isExtractingSchedule = true
        errorMessage = nil
        statusMessage = "Earl Grey is reading your schedule screenshot..."
        defer { isExtractingSchedule = false }

        let system = """
        You are Earl Grey, extracting an academic class schedule from an uploaded screenshot.
        Extract ONLY courses, days, times, locations, and formats that are clearly visible.
        Never invent missing dates, classrooms, instructors, or times. If any field is unclear or truncated, leave it empty and note the uncertainty in "uncertainty_note".
        Return ONLY valid JSON:
        {
          "courses": [
            {
              "course_name": "Constitutional Law",
              "course_code": "PLAW 301",
              "days": "Mon / Wed",
              "start_time": "10:00 AM",
              "end_time": "11:15 AM",
              "location": "Room 412",
              "delivery_format": "In-Person",
              "uncertainty_note": ""
            }
          ]
        }
        """

        do {
            let reply = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: system,
                historyMessages: [],
                userPrompt: "Extract every visible course from this academic schedule screenshot into the requested JSON schema.",
                userImageData: imageData,
                maxTokens: 1500
            )
            let courses = Self.parseExtractedScheduleCourses(from: reply)
            guard !courses.isEmpty else {
                errorMessage = "Could not extract structured courses from that image. Try a clearer screenshot or ask Earl Grey directly."
                statusMessage = "No courses extracted."
                return
            }
            pendingScheduleReviewCourses = courses
            statusMessage = "Extracted \(courses.count) courses for your review."
        } catch {
            errorMessage = "\(target.label) unavailable: \(error.localizedDescription)"
            statusMessage = "Schedule extraction failed."
        }
    }

    public static func parseExtractedScheduleCourses(from raw: String) -> [AcademicScheduleCourse] {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}"),
              start < end,
              let data = String(raw[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["courses"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { row -> AcademicScheduleCourse? in
            let name = (row["course_name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return AcademicScheduleCourse(
                courseName: name,
                courseCode: (row["course_code"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                days: (row["days"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                startTime: (row["start_time"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                endTime: (row["end_time"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                location: (row["location"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                deliveryFormat: (row["delivery_format"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                uncertaintyNote: (row["uncertainty_note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
    }

    public func sendDirectAsk(_ customPrompt: String? = nil) async {
        guard !isBusy, !isUploadingDocument else { return }
        isBusy = true
        let operationID = UUID()
        chatOperationID = operationID
        let task = Task { await performDirectAsk(customPrompt, operationID: operationID) }
        chatTask = task
        await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        if chatOperationID == operationID {
            isBusy = false
            chatTask = nil
            chatOperationID = nil
            streamingMessageID = nil
        }
    }

    private func performDirectAsk(_ customPrompt: String?, operationID: UUID) async {
        let prompt = (customPrompt ?? directPrompt).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        let decision = directAskPolicyDecision
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Blocked by Strict No AI policy."
            return
        }

        guard let target = config.activeInferenceTarget else {
            errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings."
            statusMessage = "No AI host configured."
            return
        }

        let attachedImage = pendingAttachmentImageData
        let attachedDocuments = pendingDocuments
        let server = Self.openWebUIBaseURLString(target.url)
        let conversationDocuments = directMessages.flatMap { $0.documents ?? [] } + attachedDocuments
        guard conversationDocuments.allSatisfy({ $0.server == server }) else {
            errorMessage = "This conversation contains documents uploaded to a different AI server. Return to that server or start a new conversation to upload them here."
            return
        }
        let labels = (attachedImage != nil ? [pendingAttachmentLabel ?? "Attached Image"] : []) + attachedDocuments.map(\.name)
        let attachedLabel = labels.isEmpty ? nil : labels.joined(separator: ", ")

        if customPrompt == nil { directPrompt = "" }

        let priorHistory = Array(directMessages.suffix(12))
        directMessages.append(DirectDeskMessage(isUser: true, text: prompt, attachmentLabel: attachedLabel,
                                              imageData: attachedImage, documents: attachedDocuments.isEmpty ? nil : attachedDocuments))
        persistActiveConversation(firstPromptHint: prompt)

        let replyID = UUID()
        streamingMessageID = replyID
        directMessages.append(DirectDeskMessage(id: replyID, isUser: false, text: "", engineLabel: target.label,
                                              completionState: "streaming", modelID: target.model))
        let files = directMessages.flatMap { $0.documents ?? [] }
            .filter { $0.server == Self.openWebUIBaseURLString(target.url) }
        errorMessage = nil
        statusMessage = "Asking Earl Grey..."

        var systemPrompt = """
        You are Earl Grey, a warm, articulate, scholarly British-voiced legal research assistant and study companion inside Chambers, helping pre-law and law students understand cases deeply and speak with poise in seminar. \
        Respond conversationally in clear, flowing prose like a trusted senior associate sitting across the desk—avoid robotic AI-chatbot formatting, heavy markdown headings, or repetitive sign-off clichés. Use natural IRAC structure when the student or question calls for it, and keep explanations crisp and human. \
        Stay strictly grounded in supplied case facts or attachments, clearly distinguish verified source text from interpretation or uncertainty, and never invent case law, citations, or dates.
        """
        if let brief = resolvedAskGuidedBrief {
            var contextParts: [String] = []
            if let cit = brief.document.citation, !cit.isEmpty {
                contextParts.append("PROVENANCE: \(brief.document.title), \(cit) (\(brief.document.courtName ?? "Court") \(brief.document.decisionDate ?? ""))")
            }
            if let breakdown = brief.sterlingBreakdown {
                if !breakdown.overview.isEmpty {
                    contextParts.append("SAVED EARL GREY OVERVIEW:\n\(breakdown.overview)")
                }
                if let points = breakdown.speakingPoints, !points.isEmpty {
                    contextParts.append("SEMINAR TALKING POINTS:\n" + points.map { "- \($0)" }.joined(separator: "\n"))
                }
                for step in GuidedBriefStep.allCases {
                    let studentText = brief.text(for: step).trimmingCharacters(in: .whitespacesAndNewlines)
                    let savedText = (breakdown.steps[step] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !studentText.isEmpty {
                        contextParts.append("\(step.title.uppercased()) (Student Draft): \(studentText)")
                    } else if !savedText.isEmpty {
                        contextParts.append("\(step.title.uppercased()) (Saved Analysis): \(savedText)")
                    }
                }
                if !breakdown.citedChunks.isEmpty {
                    let quoteLines = breakdown.citedChunks.prefix(6).map { "p. \($0.jumpPageNumber) (\($0.speakerRole.rawValue)): \"\($0.quote)\"" }
                    contextParts.append("VERIFIED QUOTES:\n" + quoteLines.joined(separator: "\n"))
                }
            } else {
                for step in GuidedBriefStep.allCases {
                    let studentText = brief.text(for: step).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !studentText.isEmpty {
                        contextParts.append("\(step.title.uppercased()): \(studentText)")
                    }
                }
                if !brief.anchors.isEmpty {
                    let pinLines = brief.anchors.prefix(6).map { "p. \($0.displayPageNumber) (\($0.speakerRole.rawValue)): \"\($0.quotedText)\"" }
                    contextParts.append("PINNED QUOTES:\n" + pinLines.joined(separator: "\n"))
                }
            }
            if !brief.teachExplanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                contextParts.append("STUDENT OWN-WORDS SYNTHESIS:\n\(brief.teachExplanation)")
            }
            if contextParts.isEmpty {
                let excerpts = PDFChunkExtractor.extractBalancedChunks(
                    from: guidedBriefStore.pdfURL(for: brief),
                    maxCharactersPerChunk: 700,
                    maxTotalChunks: 5
                )
                if !excerpts.isEmpty {
                    let excerptLines = excerpts.map { "[p. \($0.pageNumber) · \($0.sectionHint.rawValue)]\n\($0.text)" }
                    contextParts.append("OPINION EXCERPTS:\n" + excerptLines.joined(separator: "\n\n"))
                }
            }
            if !contextParts.isEmpty {
                systemPrompt += "\n\nACTIVE CASE DESK CONTEXT (\(brief.document.title)):\n" + contextParts.joined(separator: "\n\n")
            } else {
                systemPrompt += "\n\nACTIVE CASE DESK OPINION: \(brief.document.title) (\(brief.document.pageCount) pages)."
            }
        } else if let rec = resolvedAskLegacyRecord {
            let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
                .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
                .joined(separator: "\n")
            systemPrompt += "\n\nACTIVE CASE CONTEXT (\(rec.sourceTitle)):\n\(iracBlock)"
        }

        do {
            let reply = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: systemPrompt,
                historyMessages: priorHistory,
                userPrompt: prompt,
                userImageData: attachedImage,
                documents: files,
                responseMessageID: replyID,
                maxTokens: target.model == "earl-deep" ? 16384 : 8192,
                timeoutInterval: 300,
                onUpdate: { [weak self] reply in
                    await self?.applyStreamReply(reply, messageID: replyID, operationID: operationID)
                }
            )
            guard chatOperationID == operationID else { return }
            if let index = directMessages.firstIndex(where: { $0.id == replyID }) {
                directMessages[index].text = reply
                directMessages[index].completionState = "complete"
            }
            if attachedImage != nil {
                clearAttachedImage()
            }
            pendingDocuments.removeAll { attachedDocuments.contains($0) }
            persistActiveConversation(firstPromptHint: prompt)
            isBusy = false
            statusMessage = "Responded via \(target.label)."
        } catch {
            guard chatOperationID == operationID else { return }
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                cancelDirectAsk()
                return
            }
            if let index = directMessages.firstIndex(where: { $0.id == replyID }) {
                directMessages[index].completionState = "failed"
            }
            persistActiveConversation(firstPromptHint: prompt)
            isBusy = false
            errorMessage = "\(target.label) unavailable: \(error.localizedDescription). Your conversation and saved readings remain intact offline."
            statusMessage = "Connection failed."
        }
    }

    private enum ModelProbeResult {
        case matched([String])
        case emptyJSONList
        case notThisAPIStyle
    }

    private static func parseModelIDs(from data: Data) -> [String]? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]] else {
            return nil
        }
        return list.compactMap { item in
            guard let id = item["id"] as? String else { return nil }
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    private static func selectPreferredModelID(from ids: [String], preferredModel: String) -> String? {
        let trimmedPreferred = preferredModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPreferred.isEmpty,
           let exact = ids.first(where: { $0.caseInsensitiveCompare(trimmedPreferred) == .orderedSame }) {
            return exact
        }
        if let charlesWorkspace = ids.first(where: { $0 == "charles---law-assistant" }) {
            return charlesWorkspace
        }
        if let qwen = ids.first(where: { $0.localizedCaseInsensitiveContains("qwen") }) {
            return qwen
        }
        return ids.first
    }

    private func probeModelsEndpoint(
        baseURLString: String,
        style: InferenceAPIStyle,
        token: String
    ) async throws -> ModelProbeResult {
        guard let url = Self.modelsEndpointURL(from: Self.openWebUIBaseURLString(baseURLString), style: style) else {
            throw URLError(.badURL)
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let cleanToken = Self.sanitizedBearerToken(token)
        if !cleanToken.isEmpty {
            req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await hubRequestLoader(OmenHubTransport.prepare(req))
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "CharlesPro", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid server response from \(url.path)."])
        }

        if http.statusCode == 401 || http.statusCode == 403 {
            let serverDetail = Self.extractServerErrorDetail(from: data)
            let message = Self.authErrorMessage(
                statusCode: http.statusCode,
                style: style,
                cleanToken: cleanToken,
                serverDetail: serverDetail
            )
            throw NSError(domain: "CharlesPro", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: message])
        }

        if http.statusCode == 404 || http.statusCode == 405 {
            return .notThisAPIStyle
        }

        guard (200...299).contains(http.statusCode) else {
            let snippet = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140) ?? ""
            let detail = snippet.isEmpty ? "HTTP \(http.statusCode)" : "HTTP \(http.statusCode) (\(snippet))"
            throw NSError(domain: "CharlesPro", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: detail])
        }

        guard let ids = Self.parseModelIDs(from: data) else {
            // Open WebUI serves SPA HTML (200 text/html) for unknown paths like /v1/models.
            // Never mistake HTML or non-JSON responses for a valid OpenAI /v1/models payload.
            return .notThisAPIStyle
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let list = json["data"] as? [[String: Any]] {
            var seen = Set<String>()
            availableModels = list.compactMap { item in
                guard let id = item["id"] as? String, !id.isEmpty, seen.insert(id).inserted else { return nil }
                return HubModel(id: id, name: HubModel.presets.contains(where: { $0.id == id }) ? HubModel.label(id) : (item["name"] as? String ?? id))
            }
            if availableModels.isEmpty { availableModels = HubModel.presets }
        }
        return ids.isEmpty ? .emptyJSONList : .matched(ids)
    }

    private func resolveInferenceBackend(
        baseURLString: String,
        preferredModel: String,
        token: String
    ) async throws -> (style: InferenceAPIStyle, modelID: String) {
        let primaryStyle = Self.preferredAPIStyle(forRawURLString: baseURLString)
        let secondaryStyle: InferenceAPIStyle = (primaryStyle == .openAICompatible) ? .openWebUI : .openAICompatible

        for style in [primaryStyle, secondaryStyle] {
            let probe: ModelProbeResult
            do {
                probe = try await probeModelsEndpoint(baseURLString: baseURLString, style: style, token: token)
            } catch {
                if error is CancellationError || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                if [401, 403].contains((error as NSError).code) { throw error }
                modelDiscoveryStatus = "Using standard Brains while model discovery is unavailable."
                continue
            }
            switch probe {
            case .matched(let ids):
                if ["earl-fast", "earl-deep"].contains(preferredModel), !ids.contains(preferredModel) {
                    throw HubError.message("\(HubModel.label(preferredModel)) is not available on this server. Refresh the Brain list and choose an available model.")
                }
                let chosen = Self.selectPreferredModelID(from: ids, preferredModel: preferredModel) ?? preferredModel
                return (style, chosen)
            case .emptyJSONList:
                if !preferredModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return (style, preferredModel)
                }
                throw NSError(domain: "CharlesPro", code: -2, userInfo: [NSLocalizedDescriptionKey: "No models reported by server at \(style == .openWebUI ? "/api/models" : "/v1/models")."])
            case .notThisAPIStyle:
                continue
            }
        }

        // Some gateways do not expose discovery; still allow the verified presets.
        availableModels = HubModel.presets
        return (primaryStyle, preferredModel.isEmpty ? HubModel.lawID : preferredModel)
    }

    // MARK: - Organic Case-Specific Socratic Drill (Earl Grey)

    public func generateCaseSocraticDrill(for briefId: UUID) async {
        guard let idx = guidedBriefs.firstIndex(where: { $0.id == briefId }) else { return }
        let brief = guidedBriefs[idx]
        let policyDecision = CoursePolicyGate.evaluate(
            action: .hypotheticalGeneration,
            activeRecordPolicyRaw: brief.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: brief.document.title
        )
        guard policyDecision.isAllowed else {
            caseSocraticError = policyDecision.blockedMessage
            return
        }
        guard let target = config.activeInferenceTarget else {
            caseSocraticError = "Configure your AI server in Settings to generate case-specific cold-call questions."
            return
        }

        isGeneratingCaseSocratic = true
        caseSocraticError = nil

        var contextParts: [String] = ["CASE TITLE: \(brief.document.title)"]
        if let breakdown = brief.sterlingBreakdown, !breakdown.overview.isEmpty {
            contextParts.append("OVERVIEW:\n\(breakdown.overview)")
        }
        for step in GuidedBriefStep.allCases {
            let text = brief.text(for: step).trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                contextParts.append("\(step.title.uppercased()) (Student Draft): \(text)")
            }
        }
        if contextParts.count < 3 {
            let chunks = PDFChunkExtractor.extractBalancedChunks(
                from: guidedBriefStore.pdfURL(for: brief),
                maxCharactersPerChunk: 750,
                maxTotalChunks: 6
            )
            if !chunks.isEmpty {
                contextParts.append("OPINION EXCERPTS:\n" + chunks.map { "[p. \($0.pageNumber) · \($0.sectionHint.rawValue)]\n\($0.text)" }.joined(separator: "\n\n"))
            }
        }

        let system = """
        You are Earl Grey, a sharp but encouraging law professor inside Chambers preparing a law student for cold-call questioning on ONE specific case.
        Generate 3 organic, case-specific Socratic cold-call questions tailored specifically to this opinion's actual parties, facts, procedural posture, reasoning, and holding or dissent.
        Never write generic questions that could fit any random case.
        Respond strictly with valid JSON matching this schema:
        {
          "questions": [
            {
              "focus_area": "Specific doctrinal/factual issue in this case",
              "prompt": "Sharp cold-call question referencing concrete facts/reasoning from this decision",
              "anchor_page": 2,
              "hint": "Concise 1-2 sentence hint pointing the student to what to weigh"
            }
          ]
        }
        """

        let user = """
        Write 3 distinct organic cold-call questions grounded strictly in this case:

        \(contextParts.joined(separator: "\n\n"))
        """

        do {
            let raw = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: system,
                userPrompt: user,
                maxTokens: 2400,
                timeoutInterval: 150
            )
            let parsed = Self.parseOrganicSocraticQuestions(from: raw)
            guard !parsed.isEmpty else {
                caseSocraticError = "Could not structure questions from Earl Grey's reply. Try again."
                isGeneratingCaseSocratic = false
                return
            }
            if let refreshIdx = guidedBriefs.firstIndex(where: { $0.id == briefId }) {
                guidedBriefs[refreshIdx].organicSocraticQuestions = parsed
                guidedBriefs[refreshIdx].updatedAt = Date()
                saveGuidedBrief(guidedBriefs[refreshIdx])
            }
            isGeneratingCaseSocratic = false
        } catch {
            isGeneratingCaseSocratic = false
            caseSocraticError = "\(target.label) unavailable: \(error.localizedDescription)"
        }
    }

    public func evaluateCaseSocraticAnswer(briefId: UUID, questionId: UUID) async {
        guard let idx = guidedBriefs.firstIndex(where: { $0.id == briefId }),
              let qIdx = guidedBriefs[idx].organicSocraticQuestions?.firstIndex(where: { $0.id == questionId }) else { return }
        let brief = guidedBriefs[idx]
        guard let question = brief.organicSocraticQuestions?[qIdx] else { return }
        let answer = question.studentAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return }

        let policyDecision = CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: brief.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: brief.document.title
        )
        guard policyDecision.isAllowed else {
            caseSocraticError = policyDecision.blockedMessage
            return
        }
        guard let target = config.activeInferenceTarget else {
            caseSocraticError = "Configure your AI server in Settings to receive Earl Grey's critique."
            return
        }

        evaluatingCaseSocraticId = questionId
        caseSocraticError = nil

        let system = """
        You are Earl Grey evaluating a student's cold-call answer on \(brief.document.title).
        Give concise, high-impact professorial feedback in 2–4 complete sentences: note what landed accurately, point out any doctrinal or factual gap against the opinion, and give a crisp tip to articulate it cleanly in class.
        """
        let overview = brief.sterlingBreakdown?.overview ?? ""
        let user = """
        CASE: \(brief.document.title)
        \(overview.isEmpty ? "" : "CASE SUMMARY: \(overview)\n")
        QUESTION (\(question.focusArea)): \(question.prompt)

        STUDENT'S ANSWER: \(answer)
        """

        do {
            let reply = try await queryChatCompletions(
                baseURLString: target.url,
                model: target.model,
                token: config.bearerToken,
                systemPrompt: system,
                userPrompt: user,
                maxTokens: 2000,
                timeoutInterval: 120
            )
            if let refreshIdx = guidedBriefs.firstIndex(where: { $0.id == briefId }),
               let refreshQIdx = guidedBriefs[refreshIdx].organicSocraticQuestions?.firstIndex(where: { $0.id == questionId }) {
                guidedBriefs[refreshIdx].organicSocraticQuestions?[refreshQIdx].earlGreyCritique = reply
                guidedBriefs[refreshIdx].updatedAt = Date()
                saveGuidedBrief(guidedBriefs[refreshIdx])
            }
            evaluatingCaseSocraticId = nil
        } catch {
            evaluatingCaseSocraticId = nil
            caseSocraticError = "\(target.label) unavailable: \(error.localizedDescription)"
        }
    }

    public static func parseOrganicSocraticQuestions(from raw: String) -> [OrganicSocraticQuestion] {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}"),
              start < end,
              let data = String(raw[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = obj["questions"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { row -> OrganicSocraticQuestion? in
            let prompt = (row["prompt"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prompt.isEmpty else { return nil }
            let focus = (row["focus_area"] as? String ?? "Case Analysis").trimmingCharacters(in: .whitespacesAndNewlines)
            let hint = (row["hint"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let page = row["anchor_page"] as? Int
            return OrganicSocraticQuestion(
                focusArea: focus.isEmpty ? "Case Analysis" : focus,
                prompt: prompt,
                anchorPage: page,
                guidanceHint: hint
            )
        }
    }

    public func requestEarlGreyCompletion(
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int = 2000,
        timeoutInterval: TimeInterval = 140
    ) async throws -> String {
        guard workspacePolicy != .strictNoAI else {
            throw NSError(
                domain: "CharlesPro",
                code: 403,
                userInfo: [NSLocalizedDescriptionKey: CoursePolicyGate.evaluate(action: .directAsk, activeRecordPolicyRaw: nil, workspacePolicy: workspacePolicy, isCaseAssociated: false, contextLabel: nil).blockedMessage ?? "Blocked by Strict No AI policy."]
            )
        }
        guard let target = config.activeInferenceTarget else {
            throw NSError(
                domain: "CharlesPro",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Configure your AI Server URL in Settings first."]
            )
        }
        return try await queryChatCompletions(
            baseURLString: target.url,
            model: target.model,
            token: config.bearerToken,
            systemPrompt: systemPrompt,
            userPrompt: userPrompt,
            maxTokens: maxTokens,
            timeoutInterval: timeoutInterval
        )
    }

    private func queryChatCompletions(
        baseURLString: String,
        model: String,
        token: String,
        systemPrompt: String,
        historyMessages: [DirectDeskMessage] = [],
        userPrompt: String,
        userImageData: Data? = nil,
        documents: [HubDocumentReference] = [],
        responseMessageID: UUID? = nil,
        maxTokens: Int = 8192,
        timeoutInterval: TimeInterval = 300,
        onUpdate: @escaping HubStreamUpdate = { _ in }
    ) async throws -> String {
        let resolved = try await resolveInferenceBackend(
            baseURLString: baseURLString, preferredModel: model, token: token
        )
        try Task.checkCancellation()
        if let responseMessageID, let index = directMessages.firstIndex(where: { $0.id == responseMessageID }) {
            directMessages[index].modelID = resolved.modelID
        }
        return try await sendChatCompletionsRequest(
            baseURLString: baseURLString, style: resolved.style, model: resolved.modelID,
            token: token, systemPrompt: systemPrompt, historyMessages: historyMessages,
            userPrompt: userPrompt, userImageData: userImageData, documents: documents,
            maxTokens: maxTokens, timeoutInterval: timeoutInterval, onUpdate: onUpdate
        )
    }

    private func sendChatCompletionsRequest(
        baseURLString: String,
        style: InferenceAPIStyle,
        model: String,
        token: String,
        systemPrompt: String,
        historyMessages: [DirectDeskMessage] = [],
        userPrompt: String,
        userImageData: Data? = nil,
        documents: [HubDocumentReference] = [],
        maxTokens: Int,
        timeoutInterval: TimeInterval,
        onUpdate: @escaping HubStreamUpdate = { _ in }
    ) async throws -> String {
        // /api preserves Open WebUI preset tools and file retrieval. Discovery and
        // upload always use Open WebUI directly, even when inference uses the router.
        let isOpenWebUI = style == .openWebUI || !documents.isEmpty
        let actualStyle: InferenceAPIStyle = isOpenWebUI ? .openWebUI : style
        var chatBase = baseURLString
        if config.selectedBackend == .omen && config.usePriorityRouter {
            chatBase = Self.openWebUIBaseURLString(baseURLString) + "/greystone-router"
        }
        guard let url = Self.chatCompletionsEndpointURL(from: chatBase, style: actualStyle) else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = max(360, timeoutInterval)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(model == "earl-deep" ? "specialist" : "interactive", forHTTPHeaderField: "X-Greystone-Priority")
        let cleanToken = Self.sanitizedBearerToken(token)
        if !cleanToken.isEmpty { request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization") }

        var messages: [[String: Any]] = [["role": "system", "content": systemPrompt]]
        for turn in historyMessages where !turn.text.isEmpty && turn.completionState != "streaming" {
            messages.append(["role": turn.isUser ? "user" : "assistant",
                             "content": Self.wireContent(text: turn.isUser ? turn.text : HubThinkingText.finalAnswer(turn.text), image: turn.isUser ? turn.imageData : nil)])
        }
        messages.append(["role": "user", "content": Self.wireContent(text: userPrompt, image: userImageData)])
        let outputBudget = model == "earl-deep" ? max(16384, maxTokens) : maxTokens
        var body: [String: Any] = ["model": model, "stream": true, "max_tokens": outputBudget, "messages": messages]
        // Leave sampling, thinking, and tools to the selected Qwen4 preset. In
        // particular, never send /no_think or tools:[] over its saved configuration.
        if !documents.isEmpty {
            var seen = Set<String>()
            body["files"] = documents.filter { seen.insert($0.id).inserted }.map { ["type": "file", "id": $0.id] }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let reply = try await streamLoader(OmenHubTransport.prepare(request), onUpdate)
        try Task.checkCancellation()
        guard reply.isComplete else { throw HubError.message("Reply stream ended early. The partial answer has been kept.") }
        return HubThinkingText.finalAnswer(reply.answer)
    }

    static func imageMIMEType(_ data: Data) -> String? {
        if data.starts(with: [0xff, 0xd8, 0xff]) { return "image/jpeg" }
        if data.starts(with: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) { return "image/png" }
        if data.starts(with: Data("GIF8".utf8)) { return "image/gif" }
        if data.count >= 12, data.starts(with: Data("RIFF".utf8)), data[8..<12] == Data("WEBP".utf8) { return "image/webp" }
        return nil
    }

    private static func wireContent(text: String, image: Data?) -> Any {
        guard let image, let mime = imageMIMEType(image) else { return text }
        return [["type": "text", "text": text],
                ["type": "image_url", "image_url": ["url": "data:\(mime);base64,\(image.base64EncodedString())"]]] as [[String: Any]]
    }

    static func openWebUIBaseURLString(_ raw: String) -> String {
        var base = normalizedBaseURLString(raw)
        if base.hasSuffix("/greystone-router") { base = String(base.dropLast("/greystone-router".count)) }
        return base
    }

    public var selectedModelID: String { config.activeInferenceTarget?.model ?? HubModel.lawID }

    public var brainPickerModels: [HubModel] {
        var models = availableModels
        if !models.contains(where: { $0.id == selectedModelID }) {
            models.insert(HubModel(id: selectedModelID, name: HubModel.label(selectedModelID)), at: 0)
        }
        return models
    }

    public func selectModel(_ id: String) {
        guard !isBusy else { return }
        if config.selectedBackend == .omen { config.omenModel = id } else { config.primaryModel = id }
        // Changing Brains never writes Keychain, creates a thread, or resets history.
        var saved = config
        saved.bearerToken = ""
        if let data = try? JSONEncoder().encode(saved) { userDefaults.set(data, forKey: Self.configKey) }
    }

    public func refreshAvailableModels() async {
        guard !isRefreshingModels, directAskPolicyDecision.isAllowed,
              let target = config.activeInferenceTarget else { return }
        isRefreshingModels = true
        availableModels = HubModel.presets
        modelDiscoveryStatus = nil
        defer { isRefreshingModels = false }
        do {
            _ = try await resolveInferenceBackend(baseURLString: target.url, preferredModel: target.model, token: config.bearerToken)
            if modelDiscoveryStatus == nil { modelDiscoveryStatus = "Brains refreshed." }
        } catch {
            // Keep a successfully discovered list (e.g. the selected model was
            // removed); only use presets when no live list was obtained.
            if availableModels.isEmpty { availableModels = HubModel.presets }
            modelDiscoveryStatus = "Discovery unavailable: \(error.localizedDescription)"
        }
    }

    private func applyStreamReply(_ reply: HubReply, messageID: UUID, operationID: UUID) {
        guard chatOperationID == operationID,
              let index = directMessages.firstIndex(where: { $0.id == messageID }) else { return }
        directMessages[index].text = reply.answer
        directMessages[index].thinking = reply.thinking.isEmpty ? nil : reply.thinking
        if Date().timeIntervalSince(lastStreamCheckpoint) >= 2 {
            persistActiveConversation()
            lastStreamCheckpoint = Date()
        }
    }

    public func cancelDirectAsk() {
        guard chatOperationID != nil else { return }
        chatTask?.cancel()
        chatTask = nil
        chatOperationID = nil
        if let id = streamingMessageID, let index = directMessages.firstIndex(where: { $0.id == id }) {
            directMessages[index].completionState = "stopped"
            persistActiveConversation()
        }
        streamingMessageID = nil
        isBusy = false
        statusMessage = "Stopped. Your partial reply has been kept."
    }

    public func cancelDocumentUpload() {
        uploadTask?.cancel()
    }

    public func removePendingDocument(_ id: String) { pendingDocuments.removeAll { $0.id == id } }

    public func uploadDocument(from url: URL) async {
        guard !isUploadingDocument, !isBusy, directAskPolicyDecision.isAllowed,
              let target = config.activeInferenceTarget else { return }
        isUploadingDocument = true
        let task = Task { await performDocumentUpload(from: url, target: target.url, token: config.bearerToken) }
        uploadTask = task
        await withTaskCancellationHandler(operation: { await task.value }, onCancel: { task.cancel() })
        uploadTask = nil
        isUploadingDocument = false
    }

    private func performDocumentUpload(from url: URL, target: String, token: String) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0, size <= 50_000_000 else { throw HubError.message("Choose a document between 1 byte and 50 MB.") }
            let mimeTypes = ["pdf": "application/pdf", "txt": "text/plain", "md": "text/markdown",
                             "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                             "doc": "application/msword", "rtf": "application/rtf"]
            guard let mime = mimeTypes[url.pathExtension.lowercased()] else { throw HubError.message("Choose a PDF, Word, RTF, Markdown, or text document.") }
            let data = try await Task.detached(priority: .userInitiated) {
                try Data(contentsOf: url, options: .mappedIfSafe)
            }.value
            try Task.checkCancellation()
            let base = Self.openWebUIBaseURLString(target)
            guard let endpoint = URL(string: base + "/api/v1/files/") else { throw URLError(.badURL) }
            let boundary = "Chambers-\(UUID().uuidString)"
            let filename = url.lastPathComponent.replacingOccurrences(of: "\"", with: "_")
                .replacingOccurrences(of: "\r", with: "_").replacingOccurrences(of: "\n", with: "_")
            var body = Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8)
            body.append(data)
            body.append(Data("\r\n--\(boundary)--\r\n".utf8))
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.timeoutInterval = 300
            request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let cleanToken = Self.sanitizedBearerToken(token)
            if !cleanToken.isEmpty { request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization") }
            request.httpBody = body
            documentUploadStatus = "Uploading \(url.lastPathComponent)…"
            let (uploaded, response) = try await hubRequestLoader(OmenHubTransport.prepare(request))
            try OmenHubTransport.check(response)
            guard let json = try JSONSerialization.jsonObject(with: uploaded) as? [String: Any],
                  let id = json["id"] as? String, !id.isEmpty,
                  id.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_" )).contains($0) }) else {
                throw HubError.message("Open WebUI did not return a valid file ID.")
            }
            documentUploadStatus = "Processing \(url.lastPathComponent) on OMEN…"
            guard let statusURL = URL(string: base + "/api/v1/files/\(id)/process/status") else { throw URLError(.badURL) }
            let deadline = Date().addingTimeInterval(300)
            var completed = false
            while Date() < deadline {
                try Task.checkCancellation()
                var poll = URLRequest(url: statusURL)
                poll.timeoutInterval = 300
                poll.setValue("application/json", forHTTPHeaderField: "Accept")
                if !cleanToken.isEmpty { poll.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization") }
                let (statusData, statusResponse) = try await hubRequestLoader(OmenHubTransport.prepare(poll))
                try OmenHubTransport.check(statusResponse)
                let status = try JSONSerialization.jsonObject(with: statusData) as? [String: Any]
                if status?["status"] as? String == "completed" { completed = true; break }
                if status?["status"] as? String == "failed" { throw HubError.message("Document extraction failed on OMEN. Check Open WebUI's document processing settings and retry.") }
                guard status?["status"] as? String == "pending" else { throw HubError.message("Unexpected document processing status.") }
                try await Task.sleep(nanoseconds: 1_000_000_000)
            }
            try Task.checkCancellation()
            guard completed else { throw HubError.message("Document processing exceeded 300 seconds. Retry the upload after checking OMEN.") }
            pendingDocuments.append(HubDocumentReference(id: id, name: url.lastPathComponent, server: base))
            documentUploadStatus = "\(url.lastPathComponent) is ready. Ask Earl Grey about it."
        } catch {
            if error is CancellationError || (error as? URLError)?.code == .cancelled {
                documentUploadStatus = "Upload stopped."
            } else {
                documentUploadStatus = "Document unavailable: \(error.localizedDescription)"
            }
        }
    }

    private static func extractServerErrorDetail(from data: Data) -> String? {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let detail = json["detail"] as? String, !detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return detail.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let error = json["error"] as? String, !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return error.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? nil : String(raw.prefix(120))
    }

    private static func authErrorMessage(
        statusCode: Int,
        style: InferenceAPIStyle,
        cleanToken: String,
        serverDetail: String?
    ) -> String {
        let detailSuffix = serverDetail.map { ": \($0)" } ?? ""
        switch style {
        case .openWebUI:
            if cleanToken.isEmpty {
                return "Open WebUI authentication required (HTTP \(statusCode)\(detailSuffix)). Paste your Open WebUI sk-... API key in Settings → Access Token."
            }
            if !cleanToken.hasPrefix("sk-") {
                return "Open WebUI rejected Access Token (HTTP \(statusCode)\(detailSuffix)). Open WebUI requires an sk-... API key from Open WebUI → Settings → Account → API Keys (not the Voice Bridge token)."
            }
            return "Open WebUI rejected your sk-... API key (HTTP \(statusCode)\(detailSuffix)). Generate or copy an active key in Open WebUI → Settings → Account → API Keys."
        case .openAICompatible:
            return "Authentication required (HTTP \(statusCode)\(detailSuffix)). Check your Access Token in Settings."
        }
    }

    // MARK: - Court Forms Practice & Earl Grey Coaching

    public func askEarlGreyAboutForm(formId: UUID, customPrompt: String? = nil) async {
        guard !courtFormsStore.isAskingEarlGrey,
              var form = courtFormsStore.forms.first(where: { $0.id == formId }) else { return }

        let prompt = (customPrompt ?? courtFormsStore.activePrompt).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        let decision = CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: form.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: form.title
        )
        guard decision.isAllowed else {
            courtFormsStore.errorMessage = decision.blockedMessage
            return
        }
        guard hasConfiguredRemoteHost else {
            courtFormsStore.errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings to ask Earl Grey about this form."
            return
        }

        if customPrompt == nil { courtFormsStore.activePrompt = "" }
        courtFormsStore.errorMessage = nil
        courtFormsStore.isAskingEarlGrey = true
        defer { courtFormsStore.isAskingEarlGrey = false }

        let priorTurns = form.messages.suffix(8).map { msg in
            "\(msg.isUser ? "Student" : "Earl Grey"): \(msg.text)"
        }.joined(separator: "\n\n")
        form.messages.append(CourtFormMessage(isUser: true, text: prompt))
        form.updatedAt = Date()
        courtFormsStore.save(form)

        let formText = courtFormsStore.extractFormTextSummary(for: form)
        let fieldList = form.fields.prefix(40).map { "\($0.displayLabel) (p. \($0.page), \($0.kind.rawValue))" }.joined(separator: "; ")

        let systemPrompt = """
        You are Earl Grey, a sharp, supportive legal research assistant helping a law student or advocate examine an official court form. \
        Speak conversationally in clear, flowing prose without robotic markdown templates. \
        Explain procedural purpose, statutory requirements, what belongs in each section, and common drafting pitfalls concisely. Ground your answer strictly in the supplied form text and fields.

        FORM TITLE: \(form.title) (\(form.pageCount) pages)
        DETECTED FORM FIELDS: \(fieldList.isEmpty ? "None detected (flat PDF)" : fieldList)

        FORM TEXT:
        \(formText.isEmpty ? "(No selectable text extracted — rely on title and discussion.)" : formText)
        """

        let userPromptPayload = priorTurns.isEmpty
            ? prompt
            : "RECENT DISCUSSION:\n\(priorTurns)\n\nCURRENT QUESTION:\n\(prompt)"

        do {
            let reply = try await requestEarlGreyCompletion(
                systemPrompt: systemPrompt,
                userPrompt: userPromptPayload,
                maxTokens: 2000,
                timeoutInterval: 180
            )
            guard var refreshed = courtFormsStore.forms.first(where: { $0.id == formId }) else { return }
            refreshed.messages.append(CourtFormMessage(isUser: false, text: reply))
            refreshed.updatedAt = Date()
            courtFormsStore.save(refreshed)
        } catch {
            courtFormsStore.errorMessage = error.localizedDescription
        }
    }

    public func generateFormClassroomDrill(formId: UUID) async {
        guard !courtFormsStore.isGeneratingDrill,
              let form = courtFormsStore.forms.first(where: { $0.id == formId }) else { return }

        let decision = CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: form.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: form.title
        )
        guard decision.isAllowed else {
            courtFormsStore.errorMessage = decision.blockedMessage
            return
        }
        guard hasConfiguredRemoteHost else {
            courtFormsStore.errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings to generate scenario questions."
            return
        }

        courtFormsStore.errorMessage = nil
        courtFormsStore.isGeneratingDrill = true
        defer { courtFormsStore.isGeneratingDrill = false }

        let formText = courtFormsStore.extractFormTextSummary(for: form)
        let fieldList = form.fields.prefix(40).map(\.displayLabel).joined(separator: ", ")

        let systemPrompt = """
        You are Earl Grey, creating a concise procedural scenario and issue-spotting questions for a law student analyzing ONE specific court form.
        Return ONLY valid JSON matching this schema:
        {
          "scenario": "A concise 3-4 sentence procedural fact pattern with parties, court/county, and posture suited for analyzing this form.",
          "questions": [
            { "focus_area": "Procedural Rule", "prompt": "Specific question grounded in the form text or fields." },
            { "focus_area": "Drafting & Fields", "prompt": "Specific question about what facts or boxes must be completed on this form." },
            { "focus_area": "Pitfall Check", "prompt": "A sharp question examining timing, service, verification, or common procedural errors." }
          ]
        }
        FORM TITLE: \(form.title)
        FIELDS: \(fieldList.isEmpty ? "None detected" : fieldList)
        FORM TEXT:
        \(formText.isEmpty ? "(No selectable text extracted)" : formText)
        """

        do {
            let raw = try await requestEarlGreyCompletion(
                systemPrompt: systemPrompt,
                userPrompt: "Create a concise procedural scenario and 3 issue-spotting questions for \(form.title).",
                maxTokens: 2000,
                timeoutInterval: 180
            )
            let parsed = CourtFormsPracticeStore.parseDrillResponse(from: raw)
            guard !parsed.questions.isEmpty else {
                courtFormsStore.errorMessage = "Could not structure scenario questions from Earl Grey's reply. Try again."
                return
            }
            guard var refreshed = courtFormsStore.forms.first(where: { $0.id == formId }) else { return }
            refreshed.scenarioSummary = parsed.scenario
            refreshed.practiceQuestions = parsed.questions
            refreshed.updatedAt = Date()
            courtFormsStore.save(refreshed)
        } catch {
            courtFormsStore.errorMessage = error.localizedDescription
        }
    }

    public func evaluateFormPracticeAnswer(formId: UUID, questionId: UUID) async {
        guard courtFormsStore.evaluatingQuestionId == nil,
              let form = courtFormsStore.forms.first(where: { $0.id == formId }),
              let question = form.practiceQuestions.first(where: { $0.id == questionId }) else { return }

        let answer = question.studentAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty else { return }

        let decision = CoursePolicyGate.evaluate(
            action: .socraticEvaluation,
            activeRecordPolicyRaw: form.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: true,
            contextLabel: form.title
        )
        guard decision.isAllowed else {
            courtFormsStore.errorMessage = decision.blockedMessage
            return
        }
        guard hasConfiguredRemoteHost else {
            courtFormsStore.errorMessage = "Configure your \(config.selectedBackend.label) HTTPS URL in Settings to evaluate your answer."
            return
        }

        courtFormsStore.errorMessage = nil
        courtFormsStore.evaluatingQuestionId = questionId
        defer { courtFormsStore.evaluatingQuestionId = nil }

        let formText = courtFormsStore.extractFormTextSummary(for: form, maxCharacters: 8_000)
        let systemPrompt = """
        You are Earl Grey evaluating a student's procedural analysis of the court form "\(form.title)".
        Respond concisely in 3-5 warm, clear sentences: confirm what is accurate, point out any procedural gap or missing element from the form, and give one sharp takeaway.
        SCENARIO: \(form.scenarioSummary ?? "None")
        FORM TEXT:
        \(formText)
        """

        do {
            let reply = try await requestEarlGreyCompletion(
                systemPrompt: systemPrompt,
                userPrompt: "Question (\(question.focusArea)): \(question.prompt)\n\nStudent Answer: \(answer)",
                maxTokens: 1000,
                timeoutInterval: 150
            )
            guard var refreshed = courtFormsStore.forms.first(where: { $0.id == formId }),
                  let qIdx = refreshed.practiceQuestions.firstIndex(where: { $0.id == questionId }) else { return }
            refreshed.practiceQuestions[qIdx].earlGreyCritique = reply
            refreshed.updatedAt = Date()
            courtFormsStore.save(refreshed)
        } catch {
            courtFormsStore.errorMessage = error.localizedDescription
        }
    }
}
