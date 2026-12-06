import Foundation

// MARK: - Tailscale Multi-Device Endpoint Configuration
// Routes Chambers clients (iPhone, iPad, Mac, Apple Watch) over private Tailscale HTTPS
// directly to the user's selected inference backend (HP OMEN primary by default; zero automatic Mac fallback).

public enum InferenceHostBackend: String, CaseIterable, Codable, Identifiable, Sendable {
    case omen = "omen"
    case custom = "custom"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .omen: return "Primary AI Server"
        case .custom: return "Secondary AI Server"
        }
    }
}

public struct CharlesProEndpointConfig: Codable, Equatable, Sendable {
    public var selectedBackend: InferenceHostBackend
    public var omenURL: String
    public var omenModel: String
    public var primaryURL: String
    public var primaryModel: String
    public var fallbackURL: String
    public var fallbackModel: String
    public var bearerToken: String
    public var usePriorityRouter: Bool
    private var modelSelectionVersion: Int

    public init(
        selectedBackend: InferenceHostBackend = .omen,
        omenURL: String = "",
        omenModel: String = HubModel.lawID,
        primaryURL: String = "",
        primaryModel: String = HubModel.lawID,
        fallbackURL: String = "",
        fallbackModel: String = HubModel.lawID,
        bearerToken: String = "",
        usePriorityRouter: Bool = true
    ) {
        self.selectedBackend = selectedBackend
        let trimmedOMEN = omenURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFallback = fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.omenURL = trimmedOMEN.isEmpty
            ? (trimmedFallback.isEmpty ? "https://blessedbook3.taildf04a1.ts.net" : trimmedFallback)
            : trimmedOMEN
        self.omenModel = omenModel.isEmpty ? HubModel.lawID : omenModel
        self.primaryURL = primaryURL
        self.primaryModel = primaryModel
        self.fallbackURL = fallbackURL
        self.fallbackModel = fallbackModel
        self.bearerToken = bearerToken
        self.usePriorityRouter = usePriorityRouter
        self.modelSelectionVersion = 2
    }

    public enum CodingKeys: String, CodingKey {
        case selectedBackend
        case omenURL
        case omenModel
        case primaryURL
        case primaryModel
        case fallbackURL
        case fallbackModel
        case bearerToken
        case usePriorityRouter
        case modelSelectionVersion
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedFallbackURL = try c.decodeIfPresent(String.self, forKey: .fallbackURL) ?? ""
        let decodedFallbackModel = try c.decodeIfPresent(String.self, forKey: .fallbackModel) ?? HubModel.lawID
        let decodedOMENURL = try c.decodeIfPresent(String.self, forKey: .omenURL) ?? ""
        let decodedOMENModel = try c.decodeIfPresent(String.self, forKey: .omenModel) ?? decodedFallbackModel

        self.selectedBackend = try c.decodeIfPresent(InferenceHostBackend.self, forKey: .selectedBackend) ?? .omen
        self.omenURL = decodedOMENURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? decodedFallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
            : decodedOMENURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let selectionVersion = try c.decodeIfPresent(Int.self, forKey: .modelSelectionVersion) ?? 1
        self.omenModel = selectionVersion < 2 ? HubModel.migrated(decodedOMENModel) : decodedOMENModel
        self.primaryURL = try c.decodeIfPresent(String.self, forKey: .primaryURL) ?? ""
        self.primaryModel = try c.decodeIfPresent(String.self, forKey: .primaryModel) ?? HubModel.lawID
        self.fallbackURL = decodedFallbackURL
        self.fallbackModel = decodedFallbackModel
        self.bearerToken = try c.decodeIfPresent(String.self, forKey: .bearerToken) ?? ""
        self.usePriorityRouter = try c.decodeIfPresent(Bool.self, forKey: .usePriorityRouter) ?? true
        self.modelSelectionVersion = 2
    }

    /// Returns the single active inference endpoint for the selected backend.
    /// When `.omen` is selected, never falls back to `primaryURL` (Mac).
    public var activeInferenceTarget: (url: String, model: String, label: String)? {
        switch selectedBackend {
        case .omen:
            let direct = omenURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let legacy = fallbackURL.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedURL = direct.isEmpty ? legacy : direct
            guard !resolvedURL.isEmpty else { return nil }
            let resolvedModel = omenModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? fallbackModel
                : omenModel
            return (resolvedURL, resolvedModel, "Earl Grey")
        case .custom:
            let resolvedURL = primaryURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolvedURL.isEmpty else { return nil }
            return (resolvedURL, primaryModel, "Earl Grey (Secondary)")
        }
    }
}

public enum MobileWorkspaceTab: String, CaseIterable, Identifiable {
    case home = "Home"
    case brief = "Case Desk"
    case forms = "Court Forms"
    case ethics = "ABA & ARDC"
    case teach = "Own Words"
    case challenge = "Socratic Drill"
    case ask = "Ask Earl Grey"
    case lsat = "LSAT Lab"
    case zen = "Zen Studio"
    case desk = "Settings"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .home: return "house"
        case .brief: return "doc.text.magnifyingglass"
        case .forms: return "doc.plaintext"
        case .ethics: return "text.book.closed"
        case .teach: return "text.quote"
        case .challenge: return "bolt.shield"
        case .ask: return "bubble.left.and.text.bubble.right"
        case .lsat: return "graduationcap"
        case .zen: return "leaf"
        case .desk: return "gearshape"
        }
    }
}

public struct DirectDeskMessage: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let isUser: Bool
    public var text: String
    public let engineLabel: String?
    public let attachmentLabel: String?
    public let timestamp: Date
    public var thinking: String?
    /// Optional fields preserve decoding of every existing saved conversation.
    public var completionState: String?
    public var modelID: String?
    public var imageData: Data?
    public var documents: [HubDocumentReference]?

    public init(
        id: UUID = UUID(),
        isUser: Bool,
        text: String,
        engineLabel: String? = nil,
        attachmentLabel: String? = nil,
        timestamp: Date = Date(),
        thinking: String? = nil,
        completionState: String? = nil,
        modelID: String? = nil,
        imageData: Data? = nil,
        documents: [HubDocumentReference]? = nil
    ) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.engineLabel = engineLabel
        self.attachmentLabel = attachmentLabel
        self.timestamp = timestamp
        self.thinking = thinking
        self.completionState = completionState
        self.modelID = modelID
        self.imageData = imageData
        self.documents = documents
    }
}

public struct EarlConversationThread: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var contextLabel: String
    public let createdAt: Date
    public var updatedAt: Date
    public var messages: [DirectDeskMessage]

    public init(
        id: UUID = UUID(),
        title: String = "New Conversation",
        contextLabel: String = "General Legal Study",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [DirectDeskMessage] = []
    ) {
        self.id = id
        self.title = title
        self.contextLabel = contextLabel
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
    }
}

public struct AcademicScheduleCourse: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var courseName: String
    public var courseCode: String
    public var days: String
    public var startTime: String
    public var endTime: String
    public var location: String
    public var deliveryFormat: String
    public var uncertaintyNote: String

    public init(
        id: UUID = UUID(),
        courseName: String,
        courseCode: String = "",
        days: String = "",
        startTime: String = "",
        endTime: String = "",
        location: String = "",
        deliveryFormat: String = "",
        uncertaintyNote: String = ""
    ) {
        self.id = id
        self.courseName = courseName
        self.courseCode = courseCode
        self.days = days
        self.startTime = startTime
        self.endTime = endTime
        self.location = location
        self.deliveryFormat = deliveryFormat
        self.uncertaintyNote = uncertaintyNote
    }
}

// MARK: - Shared Deferred Learning Record Schema (100% compatible with CharlesProMac & Python CLI)

public struct DeferredLearningRecord: Codable, Identifiable, Equatable {
    public var id: String { recordId }

    public let recordId: String
    public let createdAt: String
    public let courseName: String
    public var policyMode: String
    public let sourceTitle: String
    public let sourceSha256: String
    public let analysis: CaseAnalysisDTO
    public let verification: VerificationReportDTO
    public var teachingSession: TeachingSessionDTO
    public var reviewCompleted: Bool
    public var socraticHistory: [SocraticHistoryEntry]
    public var studentNotes: String?

    public var resolvedPolicyMode: CoursePolicyMode {
        CoursePolicyMode.parse(policyMode, fallback: .studyOnly)
    }

    public init(
        recordId: String,
        createdAt: String,
        courseName: String,
        policyMode: String = CoursePolicyMode.studyOnly.rawValue,
        sourceTitle: String,
        sourceSha256: String,
        analysis: CaseAnalysisDTO,
        verification: VerificationReportDTO,
        teachingSession: TeachingSessionDTO,
        reviewCompleted: Bool = false,
        socraticHistory: [SocraticHistoryEntry] = [],
        studentNotes: String? = nil
    ) {
        self.recordId = recordId
        self.createdAt = createdAt
        self.courseName = courseName
        self.policyMode = policyMode
        self.sourceTitle = sourceTitle
        self.sourceSha256 = sourceSha256
        self.analysis = analysis
        self.verification = verification
        self.teachingSession = teachingSession
        self.reviewCompleted = reviewCompleted
        self.socraticHistory = socraticHistory
        self.studentNotes = studentNotes
    }

    public enum CodingKeys: String, CodingKey {
        case recordId = "record_id"
        case createdAt = "created_at"
        case courseName = "course_name"
        case policyMode = "policy_mode"
        case sourceTitle = "source_title"
        case sourceSha256 = "source_sha256"
        case analysis
        case verification
        case teachingSession = "teaching_session"
        case reviewCompleted = "review_completed"
        case socraticHistory = "socratic_history"
        case studentNotes = "student_notes"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recordId = try c.decode(String.self, forKey: .recordId)
        createdAt = try c.decode(String.self, forKey: .createdAt)
        courseName = try c.decodeIfPresent(String.self, forKey: .courseName) ?? ""
        policyMode = try c.decodeIfPresent(String.self, forKey: .policyMode) ?? CoursePolicyMode.studyOnly.rawValue
        sourceTitle = try c.decode(String.self, forKey: .sourceTitle)
        sourceSha256 = try c.decode(String.self, forKey: .sourceSha256)
        analysis = try c.decode(CaseAnalysisDTO.self, forKey: .analysis)
        verification = try c.decode(VerificationReportDTO.self, forKey: .verification)
        teachingSession = try c.decode(TeachingSessionDTO.self, forKey: .teachingSession)
        reviewCompleted = try c.decodeIfPresent(Bool.self, forKey: .reviewCompleted) ?? false
        socraticHistory = try c.decodeIfPresent([SocraticHistoryEntry].self, forKey: .socraticHistory) ?? []
        studentNotes = try c.decodeIfPresent(String.self, forKey: .studentNotes)
    }
}

public struct CaseAnalysisDTO: Codable, Equatable {
    public let caseId: String
    public let caseTitle: String
    public let sourceSha256: String
    public let engineUsed: String
    public let irac: [String: String]
    public let verifiedFacts: [String]
    public let inferences: [String]
    public let uncertainties: [String]
    public let citations: [CitationClaimDTO]
    public let externalCitations: [String]

    public enum CodingKeys: String, CodingKey {
        case caseId = "case_id"
        case caseTitle = "case_title"
        case sourceSha256 = "source_sha256"
        case engineUsed = "engine_used"
        case irac
        case verifiedFacts = "verified_facts"
        case inferences
        case uncertainties
        case citations
        case externalCitations = "external_citations"
    }
}

public struct CitationClaimDTO: Codable, Equatable, Identifiable {
    public var id: String { "\(claimedPage)-\(claimedSection)-\(quote.prefix(24))" }

    public let quote: String
    public let claimedPage: Int
    public let claimedSection: String
    public let claimedSpeaker: String
    public let supportingPoint: String?

    public enum CodingKeys: String, CodingKey {
        case quote
        case claimedPage = "claimed_page"
        case claimedSection = "claimed_section"
        case claimedSpeaker = "claimed_speaker"
        case supportingPoint = "supporting_point"
    }
}

public struct VerificationReportDTO: Codable, Equatable {
    public let overallStatus: String
    public let sourcePinned: Bool
    public let citationsVerifiedCount: Int
    public let citationsTotalCount: Int
    public let checks: [VerificationCheckDTO]
    public let citationResults: [CitationResultDTO]
    public let humanReviewQueue: [HumanReviewItemDTO]

    public var isPassed: Bool {
        overallStatus.hasPrefix("PASS")
    }

    public enum CodingKeys: String, CodingKey {
        case overallStatus = "overall_status"
        case sourcePinned = "source_pinned"
        case citationsVerifiedCount = "citations_verified_count"
        case citationsTotalCount = "citations_total_count"
        case checks
        case citationResults = "citation_results"
        case humanReviewQueue = "human_review_queue"
    }
}

public struct VerificationCheckDTO: Codable, Equatable, Identifiable {
    public var id: String { check }
    public let check: String
    public let passed: Bool
    public let status: String
    public let findings: [String]
}

public struct CitationResultDTO: Codable, Equatable, Identifiable {
    public var id: String { "\(index)-\(claimedPage)" }
    public let index: Int
    public let quote: String
    public let claimedPage: Int
    public let claimedSection: String
    public let claimedSpeaker: String
    public let status: String
    public let reason: String?

    public var verified: Bool {
        status.uppercased() == "VERIFIED"
    }

    public enum CodingKeys: String, CodingKey {
        case index
        case quote
        case claimedPage = "claimed_page"
        case claimedSection = "claimed_section"
        case claimedSpeaker = "claimed_speaker"
        case status
        case reason
    }
}

public struct HumanReviewItemDTO: Codable, Equatable, Identifiable {
    public var id: String { reviewId }
    public let reviewId: String
    public let area: String
    public let prompt: String
    public let status: String?

    public enum CodingKeys: String, CodingKey {
        case reviewId = "review_id"
        case area
        case prompt
        case status
    }
}

public struct TeachingSessionDTO: Codable, Equatable {
    public let sessionId: String
    public let overview: String
    public let controllingPrinciples: [String]
    public let sourceWalkthrough: [String]
    public let uncertaintiesToVerify: [String]
    public var socraticQuestions: [SocraticQuestionDTO]

    public enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case overview
        case controllingPrinciples = "controlling_principles"
        case sourceWalkthrough = "source_walkthrough"
        case uncertaintiesToVerify = "uncertainties_to_verify"
        case socraticQuestions = "socratic_questions"
    }
}

public struct SocraticQuestionDTO: Codable, Equatable, Identifiable {
    public var id: String { questionId }
    public let questionId: String
    public let stage: String
    public let prompt: String
    public let expectedConcepts: [String]
    public let anchorPage: Int
    public let anchorSection: String
    public let modelGuidance: String

    public enum CodingKeys: String, CodingKey {
        case questionId = "question_id"
        case stage
        case prompt
        case expectedConcepts = "expected_concepts"
        case anchorPage = "anchor_page"
        case anchorSection = "anchor_section"
        case modelGuidance = "model_guidance"
    }
}

public struct SocraticHistoryEntry: Codable, Equatable, Identifiable {
    public var id: String { "\(questionId)-\(timestamp)" }
    public let timestamp: String
    public let questionId: String
    public let stage: String
    public let studentAnswer: String
    public let evaluation: SocraticEvaluationDTO

    public enum CodingKeys: String, CodingKey {
        case timestamp
        case questionId = "question_id"
        case stage
        case studentAnswer = "student_answer"
        case evaluation
    }
}

public struct SocraticEvaluationDTO: Codable, Equatable {
    public let questionId: String
    public let stage: String
    public let verdict: String
    public let conceptCoverage: Double
    public let matchedConcepts: [String]
    public let missedConcepts: [String]
    public let anchorPage: Int
    public let anchorSection: String
    public let feedback: String
    public let modelGuidance: String

    public enum CodingKeys: String, CodingKey {
        case questionId = "question_id"
        case stage
        case verdict
        case conceptCoverage = "concept_coverage"
        case matchedConcepts = "matched_concepts"
        case missedConcepts = "missed_concepts"
        case anchorPage = "anchor_page"
        case anchorSection = "anchor_section"
        case feedback
        case modelGuidance = "model_guidance"
    }
}
