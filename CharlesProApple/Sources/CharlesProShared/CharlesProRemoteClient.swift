import Foundation
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Multiplatform Charles Pro Store (iPhone, iPad, Mac, Apple Watch)
// Uses private HTTPS Tailscale endpoint (MacBook Pro 30B-A3B primary, OMEN 8B fallback)
// and caches Deferred Learning JSON records locally for offline study.

@MainActor
public final class CharlesProMobileStore: ObservableObject {
    @Published public var config: CharlesProEndpointConfig
    @Published public var records: [DeferredLearningRecord] = []
    @Published public var selectedRecordId: String?
    @Published public var directMessages: [DirectDeskMessage] = []
    @Published public var directPrompt: String = ""
    @Published public var includeActiveCaseContext: Bool = true
    @Published public var isBusy: Bool = false
    @Published public var statusMessage: String = "Ready"
    @Published public var connectionStatus: String?
    @Published public var isTestingConnection: Bool = false
    @Published public var challengeDrafts: [String: String] = [:]
    @Published public var challengeFeedback: [String: String] = [:]
    @Published public var busyQuestionId: String?
    @Published public var isGeneratingHypo: Bool = false
    @Published public var errorMessage: String?
    @Published public var selectedTab: MobileWorkspaceTab = .brief
    @Published public var showJSONImporter: Bool = false
    @Published public var workspacePolicy: CoursePolicyMode

    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let configKey = "charles_pro_endpoint_config_v1"
    private static let workspacePolicyKey = "charles_pro_workspace_policy_v1"
    private let requestLoader: RequestLoader
    private let customSessionsDirectory: URL?

    public var selectedRecord: DeferredLearningRecord? {
        records.first(where: { $0.recordId == selectedRecordId })
    }

    public var directAskPolicyDecision: CoursePolicyDecision {
        let caseAssociated = includeActiveCaseContext && selectedRecord != nil
        return CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: selectedRecord?.policyMode,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: caseAssociated,
            contextLabel: caseAssociated ? selectedRecord?.sourceTitle : nil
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

    public init(
        requestLoader: @escaping RequestLoader = { try await URLSession.shared.data(for: $0) },
        sessionsDirectory: URL? = nil,
        initialConfig: CharlesProEndpointConfig? = nil,
        initialWorkspacePolicy: CoursePolicyMode? = nil
    ) {
        self.requestLoader = requestLoader
        self.customSessionsDirectory = sessionsDirectory
        if let initialWorkspacePolicy {
            self.workspacePolicy = initialWorkspacePolicy
        } else if let raw = UserDefaults.standard.string(forKey: Self.workspacePolicyKey) {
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
        loadLocalSessions()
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
            statusMessage = "Saved Tailscale connection settings."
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
            connectionStatus = "Enter a Tailscale HTTPS URL first."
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
            errorMessage = "Could not import session JSON: \(lastError)"
        }
    }

    public func updateStudentNotes(_ notes: String, for recordId: String) {
        guard let idx = records.firstIndex(where: { $0.recordId == recordId }) else { return }
        records[idx].studentNotes = notes
        persistRecord(records[idx])
        statusMessage = "Interpretation saved."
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
        statusMessage = "Queue cleared (archived safely)."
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

    // MARK: - Interactive Socratic Challenge (Live Tailscale Critique + Offline Fallback + Fresh Hypos)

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
        statusMessage = "Evaluating your cold-call response..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")

        let systemPrompt = """
        You are Charles, a steady, rigorous, British-voiced law professor conducting a Socratic cold call. \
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

        // Offline fallback so Challenge stays genuinely usable without Tailscale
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
            *(Offline check — connect Tailscale for live 30B Socratic feedback)*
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
            errorMessage = "Connect your MacBook Pro or OMEN Tailscale host first to generate fresh hypotheticals."
            return
        }

        isGeneratingHypo = true
        errorMessage = nil
        statusMessage = "Crafting a fresh law-school hypothetical..."

        let iracBlock = ["facts", "issue", "rule", "application", "conclusion"]
            .compactMap { k in rec.analysis.irac[k].map { "\(k.uppercased()): \($0)" } }
            .joined(separator: "\n")
        let existingPrompts = rec.teachingSession.socraticQuestions
            .map { "- \($0.prompt)" }
            .joined(separator: "\n")
        let defaultPage = rec.teachingSession.socraticQuestions.first?.anchorPage ?? 1
        let defaultSection = rec.teachingSession.socraticQuestions.first?.anchorSection ?? "OPINION"

        let systemPrompt = """
        You are Charles, a rigorous law professor writing a brand-new, exam-grade cold-call hypothetical \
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

        var lastError = "Could not reach Tailscale host."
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

    // MARK: - Tailscale OpenAI-Compatible Ask Charles (Primary MacBook Pro -> Fallback OMEN)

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
        statusMessage = "Asking Charles over Tailscale..."

        var systemPrompt = """
        You are Charles, a steady, rigorous, British-voiced academic legal study partner. \
        Be concise, candid, and strictly grounded in supplied facts. Never invent case law or citations.
        """
        if includeActiveCaseContext, let rec = selectedRecord {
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
            errorMessage = "Configure your MacBook Pro or OMEN Tailscale HTTPS URL in Queue → Connection Settings."
            statusMessage = "No Tailscale host configured."
            return
        }

        var lastError = "Could not reach any configured Tailscale host."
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

        // Propagate transport errors (offline/timeout/refused) so failover to OMEN 8B happens in seconds.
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
        userPrompt: String
    ) async throws -> String {
        guard let url = Self.chatCompletionsEndpointURL(from: baseURLString) else {
            throw URLError(.badURL)
        }

        // Auto-discover the exact model ID served by mlx_lm.server / OMEN so offline local paths never 404.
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
            "max_tokens": 1200,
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
