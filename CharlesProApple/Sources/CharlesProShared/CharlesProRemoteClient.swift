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
// Uses private HTTPS Tailscale endpoint (MacBook Pro 30B-A3B primary, OMEN 8B fallback),
// manages Guided Case Briefs with read-only opinion PDFs + Sterling Bridge verification,
// and preserves legacy Deferred Learning JSON records for offline study.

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
    @Published public var directPrompt: String = ""
    @Published public var includeActiveCaseContext: Bool = true
    @Published public var isBusy: Bool = false
    @Published public var statusMessage: String = "Ready"
    @Published public var connectionStatus: String?
    @Published public var isTestingConnection: Bool = false
    @Published public var isBreakingDownOpinion: Bool = false
    @Published public var sterlingBreakdownStatus: String?
    @Published public var sterlingBreakdownError: String?
    @Published public var challengeDrafts: [String: String] = [:]
    @Published public var challengeFeedback: [String: String] = [:]
    @Published public var busyQuestionId: String?
    @Published public var isGeneratingHypo: Bool = false
    @Published public var errorMessage: String?
    @Published public var selectedTab: MobileWorkspaceTab = .home
    @Published public var showJSONImporter: Bool = false
    @Published public var showPDFImporter: Bool = false
    @Published public var workspacePolicy: CoursePolicyMode
    @Published public var backdropStyle: ChambersBackdropStyle
    public let voice: SterlingVoiceClient

    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let configKey = "charles_pro_endpoint_config_v1"
    private static let workspacePolicyKey = "charles_pro_workspace_policy_v1"
    private static let backdropStyleKey = "chambers_backdrop_style_v1"
    private let requestLoader: RequestLoader
    private let customSessionsDirectory: URL?

    public var selectedRecord: DeferredLearningRecord? {
        records.first(where: { $0.recordId == selectedRecordId })
    }

    public var selectedGuidedBrief: GuidedCaseBrief? {
        guidedBriefs.first(where: { $0.id == selectedGuidedBriefId })
    }

    public var hasConfiguredRemoteHost: Bool {
        !config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        requestLoader: @escaping RequestLoader = { try await URLSession.shared.data(for: $0) },
        sessionsDirectory: URL? = nil,
        initialConfig: CharlesProEndpointConfig? = nil,
        initialWorkspacePolicy: CoursePolicyMode? = nil,
        initialVoiceConfig: SterlingVoiceConfig? = nil,
        voiceAudioHandler: SterlingVoiceClient.AudioPlaybackHandler? = nil
    ) {
        self.requestLoader = requestLoader
        self.customSessionsDirectory = sessionsDirectory
        if let initialWorkspacePolicy {
            self.workspacePolicy = initialWorkspacePolicy
        } else if sessionsDirectory == nil,
                  let raw = UserDefaults.standard.string(forKey: Self.workspacePolicyKey) {
            self.workspacePolicy = CoursePolicyMode.parse(raw, fallback: .studyOnly)
        } else {
            self.workspacePolicy = .studyOnly
        }
        if let initialConfig {
            self.config = initialConfig
        } else if let data = UserDefaults.standard.data(forKey: Self.configKey),
                  let decoded = try? JSONDecoder().decode(CharlesProEndpointConfig.self, from: data) {
            self.config = decoded
        } else {
            self.config = CharlesProEndpointConfig()
        }
        if let rawStyle = UserDefaults.standard.string(forKey: Self.backdropStyleKey),
           let parsedStyle = ChambersBackdropStyle(rawValue: rawStyle) {
            self.backdropStyle = parsedStyle
        } else {
            self.backdropStyle = .cobaltSkyline
        }
        self.voice = SterlingVoiceClient(
            requestLoader: requestLoader,
            initialConfig: initialVoiceConfig,
            persistToDefaults: sessionsDirectory == nil,
            audioPlaybackHandler: voiceAudioHandler
        )
        loadLocalSessions()
        loadGuidedBriefs()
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
        if trimmed.hasSuffix("/v1/chat/completions") {
            trimmed = String(trimmed.dropLast("/v1/chat/completions".count))
        } else if trimmed.hasSuffix("/v1/models") {
            trimmed = String(trimmed.dropLast("/v1/models".count))
        } else if trimmed.hasSuffix("/v1") {
            trimmed = String(trimmed.dropLast("/v1".count))
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    public static func modelsEndpointURL(from baseURLString: String) -> URL? {
        let base = normalizedBaseURLString(baseURLString)
        guard !base.isEmpty else { return nil }
        return URL(string: "\(base)/v1/models")
    }

    public static func chatCompletionsEndpointURL(from baseURLString: String) -> URL? {
        let base = normalizedBaseURLString(baseURLString)
        guard !base.isEmpty else { return nil }
        return URL(string: "\(base)/v1/chat/completions")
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

    public func saveConfig() {
        config.primaryURL = config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.fallbackURL = config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.bearerToken = config.bearerToken.trimmingCharacters(in: .whitespacesAndNewlines)
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
            statusMessage = "Saved connection settings."
            connectionStatus = "Saved locally."
        }
    }

    public func testConnection() async {
        saveConfig()
        let candidates: [(url: String, label: String)] = [
            (config.primaryURL, "MacBook Pro (30B)"),
            (config.fallbackURL, "OMEN (8B)")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            connectionStatus = "Enter a private HTTPS host URL first."
            return
        }

        isTestingConnection = true
        defer { isTestingConnection = false }

        var results: [String] = []
        for candidate in candidates {
            guard let url = Self.modelsEndpointURL(from: candidate.url) else {
                results.append("\(candidate.label): Invalid URL")
                continue
            }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8
            if !config.bearerToken.isEmpty {
                req.setValue("Bearer \(config.bearerToken)", forHTTPHeaderField: "Authorization")
            }
            do {
                let (data, response) = try await requestLoader(req)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    if let discovered = Self.parseFirstModelID(from: data) {
                        results.append("\(candidate.label): Connected (\(Self.shortModelLabel(discovered)))")
                    } else {
                        results.append("\(candidate.label): Connected")
                    }
                } else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                    results.append("\(candidate.label): HTTP \(code)")
                }
            } catch {
                results.append("\(candidate.label): \(error.localizedDescription)")
            }
        }
        connectionStatus = results.joined(separator: " • ")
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

        let candidates: [(url: String, model: String, label: String)] = [
            (config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines), config.primaryModel, "Sterling (MacBook Pro 30B)"),
            (config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines), config.fallbackModel, "Sterling (OMEN 8B)")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            sterlingBreakdownError = "Offline mode: connect your MacBook Pro or OMEN host in Settings to ask Sterling to break down this opinion."
            sterlingBreakdownStatus = "No AI host connected."
            return
        }

        let pdfURL = guidedBriefStore.pdfURL(for: brief)
        let chunks = PDFChunkExtractor.extractChunks(from: pdfURL)
        guard !chunks.isEmpty else {
            sterlingBreakdownError = "No selectable text found in this PDF. Brief manually or run OCR before asking Sterling."
            sterlingBreakdownStatus = "No selectable text."
            return
        }

        isBreakingDownOpinion = true
        sterlingBreakdownError = nil
        sterlingBreakdownStatus = "Sterling is reading \(chunks.count) page-indexed chunks..."

        let prompt = SterlingChunkVerifier.buildPrompt(
            caseTitle: brief.document.title,
            chunks: chunks
        )

        var lastError = "Could not reach any configured Sterling host."
        for candidate in candidates {
            do {
                let raw = try await queryChatCompletions(
                    baseURLString: candidate.url,
                    model: candidate.model,
                    token: config.bearerToken,
                    systemPrompt: prompt.system,
                    userPrompt: prompt.user,
                    maxTokens: 2200
                )
                let verified = SterlingChunkVerifier.verify(
                    rawResponse: raw,
                    chunks: chunks,
                    engineLabel: candidate.label,
                    hasSelectableTextLayer: brief.document.hasSelectableTextLayer
                )
                if let currentIdx = guidedBriefs.firstIndex(where: { $0.id == briefId }) {
                    guidedBriefs[currentIdx].sterlingBreakdown = verified
                    guidedBriefs[currentIdx].updatedAt = Date()
                    saveGuidedBrief(guidedBriefs[currentIdx])
                }
                isBreakingDownOpinion = false
                sterlingBreakdownStatus = "Verified \(verified.verifiedChunkCount)/\(verified.citedChunks.count) quotes via \(candidate.label)."
                return
            } catch {
                lastError = "\(candidate.label): \(error.localizedDescription)"
            }
        }

        isBreakingDownOpinion = false
        sterlingBreakdownError = lastError
        sterlingBreakdownStatus = "Sterling breakdown failed."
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
        statusMessage = "Sterling is evaluating your cold-call response..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")

        let systemPrompt = """
        You are Sterling, a steady, rigorous, British-voiced law professor conducting a Socratic cold call inside Chambers. \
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

        let candidates: [(url: String, model: String, label: String)] = [
            (config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines), config.primaryModel, "Charles Pro (Mac)"),
            (config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines), config.fallbackModel, "Charles Duo (OMEN)")
        ].filter { !$0.url.isEmpty }

        var critiqueText: String?
        var verdict = "LIVE_EVALUATED"

        for candidate in candidates {
            if let reply = try? await queryChatCompletions(
                baseURLString: candidate.url,
                model: candidate.model,
                token: config.bearerToken,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            ) {
                critiqueText = reply
                statusMessage = "Evaluated via \(candidate.label)."
                break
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

        let candidates: [(url: String, model: String, label: String)] = [
            (config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines), config.primaryModel, "Charles Pro (Mac)"),
            (config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines), config.fallbackModel, "Charles Duo (OMEN)")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            errorMessage = "Connect your MacBook Pro or OMEN host in Settings first to generate fresh hypotheticals."
            return
        }

        isGeneratingHypo = true
        errorMessage = nil
        statusMessage = "Sterling is crafting a fresh hypothetical..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")
        let existingPrompts = rec.teachingSession.socraticQuestions
            .map { "- \($0.prompt)" }
            .joined(separator: "\n")
        let defaultPage = rec.teachingSession.socraticQuestions.first?.anchorPage ?? 1
        let defaultSection = rec.teachingSession.socraticQuestions.first?.anchorSection ?? "OPINION"

        let systemPrompt = """
        You are Sterling, a rigorous law professor writing a brand-new, exam-grade cold-call hypothetical \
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

        var lastError = "Could not reach configured host."
        for candidate in candidates {
            do {
                let raw = try await queryChatCompletions(
                    baseURLString: candidate.url,
                    model: candidate.model,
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
                statusMessage = "Added a new hypothetical via \(candidate.label)."
                return
            } catch {
                lastError = "\(candidate.label): \(error.localizedDescription)"
            }
        }

        isGeneratingHypo = false
        errorMessage = lastError
        statusMessage = "Could not generate hypothetical."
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

    // MARK: - Ask Sterling (Primary MacBook Pro 30B -> Fallback OMEN 8B)

    public func sendDirectAsk(_ customPrompt: String? = nil) async {
        let prompt = (customPrompt ?? directPrompt).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        let decision = directAskPolicyDecision
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Blocked by Strict No AI policy."
            return
        }

        if customPrompt == nil { directPrompt = "" }

        directMessages.append(DirectDeskMessage(isUser: true, text: prompt))
        isBusy = true
        errorMessage = nil
        statusMessage = "Asking Sterling..."

        var systemPrompt = """
        You are Sterling, a steady, rigorous, British-voiced academic legal tutor inside Chambers. \
        Be concise, candid, and strictly grounded in supplied facts. Never invent case law or citations.
        """
        if let brief = resolvedAskGuidedBrief {
            var contextParts: [String] = []
            if let breakdown = brief.sterlingBreakdown {
                if !breakdown.overview.isEmpty {
                    contextParts.append("SAVED STERLING OVERVIEW:\n\(breakdown.overview)")
                }
                for step in GuidedBriefStep.allCases {
                    let studentText = brief.text(for: step).trimmingCharacters(in: .whitespacesAndNewlines)
                    let savedText = (breakdown.steps[step] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !studentText.isEmpty {
                        contextParts.append("\(step.title.uppercased()) (Student Draft): \(studentText)")
                    } else if !savedText.isEmpty {
                        contextParts.append("\(step.title.uppercased()) (Saved Breakdown): \(savedText)")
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

        let candidates: [(url: String, model: String, label: String)] = [
            (config.primaryURL.trimmingCharacters(in: .whitespacesAndNewlines), config.primaryModel, "Charles Pro (Mac)"),
            (config.fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines), config.fallbackModel, "Charles Duo (OMEN)")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            isBusy = false
            errorMessage = "Configure your MacBook Pro or OMEN HTTPS URL in Settings."
            statusMessage = "No AI host configured."
            return
        }

        var lastError = "Could not reach any configured host."
        for candidate in candidates {
            do {
                let reply = try await queryChatCompletions(
                    baseURLString: candidate.url,
                    model: candidate.model,
                    token: config.bearerToken,
                    systemPrompt: systemPrompt,
                    userPrompt: prompt
                )
                directMessages.append(DirectDeskMessage(isUser: false, text: reply, engineLabel: candidate.label))
                isBusy = false
                statusMessage = "Responded via \(candidate.label)."
                return
            } catch {
                lastError = "\(candidate.label): \(error.localizedDescription)"
            }
        }

        isBusy = false
        errorMessage = lastError
        statusMessage = "Connection failed."
    }

    private static func parseFirstModelID(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]],
              let firstId = list.first?["id"] as? String,
              !firstId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return firstId
    }

    private func fetchFirstServedModelID(baseURLString: String, token: String) async throws -> String? {
        guard let url = Self.modelsEndpointURL(from: baseURLString) else { return nil }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 6
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanToken.isEmpty {
            req.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await requestLoader(req)
        guard let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        return Self.parseFirstModelID(from: data)
    }

    private func queryChatCompletions(
        baseURLString: String,
        model: String,
        token: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int = 1200
    ) async throws -> String {
        guard let url = Self.chatCompletionsEndpointURL(from: baseURLString) else {
            throw URLError(.badURL)
        }

        let resolvedModel = try await fetchFirstServedModelID(baseURLString: baseURLString, token: token) ?? model

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanToken.isEmpty {
            request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": resolvedModel,
            "temperature": 0.2,
            "max_tokens": maxTokens,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": "\(userPrompt)\n/no_think"]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await requestLoader(request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            let snippet = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines).prefix(180) ?? ""
            let detail = snippet.isEmpty ? "HTTP \(code)" : "HTTP \(code) (\(snippet))"
            throw NSError(domain: "CharlesPro", code: code, userInfo: [NSLocalizedDescriptionKey: detail])
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw NSError(domain: "CharlesPro", code: -2, userInfo: [NSLocalizedDescriptionKey: "Unexpected response format."])
        }
        let cleaned = content.replacingOccurrences(
            of: #"<think>[\s\S]*?</think>"#,
            with: "",
            options: .regularExpression
        )
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
