import CharlesProMacCore
import Foundation

// MARK: - Engine & Workspace Enums (CoursePolicyMode is provided by CharlesProMacCore)

enum LocalEngineOption: String, CaseIterable, Identifiable {
    case mlx30b = "mlx:30b-a3b"
    case mlx8b = "mlx:8b"
    case offline = "offline"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .mlx30b: return "Charles Pro — Qwen3 30B-A3B (MLX)"
        case .mlx8b: return "Charles Duo — Qwen3 8B (MLX)"
        case .offline: return "Deterministic Offline (Instant)"
        }
    }

    var shortLabel: String {
        switch self {
        case .mlx30b: return "30B-A3B Pro"
        case .mlx8b: return "8B Duo"
        case .offline: return "Offline"
        }
    }

    var engineArg: String {
        self == .offline ? "offline" : "mlx"
    }

    var tierArg: String? {
        switch self {
        case .mlx30b: return "30b-a3b"
        case .mlx8b: return "8b"
        case .offline: return nil
        }
    }
}

enum WorkspaceStage: String, CaseIterable, Identifiable {
    case doStage = "DO"
    case teachStage = "TEACH"
    case challengeStage = "CHALLENGE"
    case outlinesStage = "OUTLINES"
    case askStage = "ASK CHARLES"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .doStage: return "Grounded Brief & Gate"
        case .teachStage: return "Doctrine & Audit"
        case .challengeStage: return "Socratic Cold-Call"
        case .outlinesStage: return "Living Subject Rules"
        case .askStage: return "Direct Task & Desk"
        }
    }
}

// MARK: - Direct Ask Charles Message

struct DirectDeskMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
    let engineLabel: String?
    let timestamp: Date
}

// MARK: - Deferred Learning Record Schema (mirrors charles_pro/models.py & verifier.py)

struct DeferredLearningRecord: Codable, Identifiable, Equatable {
    var id: String { recordId }

    let recordId: String
    let createdAt: String
    let courseName: String
    var policyMode: String
    let sourceTitle: String
    let sourceSha256: String
    let analysis: CaseAnalysisDTO
    let verification: VerificationReportDTO
    let teachingSession: TeachingSessionDTO
    let reviewCompleted: Bool
    let socraticHistory: [SocraticHistoryEntry]
    let studentNotes: String?

    var resolvedPolicyMode: CoursePolicyMode {
        CoursePolicyMode.parse(policyMode, fallback: .studyOnly)
    }

    enum CodingKeys: String, CodingKey {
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

    init(from decoder: Decoder) throws {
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

struct CaseAnalysisDTO: Codable, Equatable {
    let caseId: String
    let caseTitle: String
    let sourceSha256: String
    let engineUsed: String
    let irac: [String: String]
    let verifiedFacts: [String]
    let inferences: [String]
    let uncertainties: [String]
    let citations: [CitationClaimDTO]
    let externalCitations: [String]

    enum CodingKeys: String, CodingKey {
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

struct CitationClaimDTO: Codable, Equatable, Identifiable {
    var id: String { "\(claimedPage)-\(claimedSection)-\(quote.prefix(24))" }

    let quote: String
    let claimedPage: Int
    let claimedSection: String
    let claimedSpeaker: String
    let supportingPoint: String?

    enum CodingKeys: String, CodingKey {
        case quote
        case claimedPage = "claimed_page"
        case claimedSection = "claimed_section"
        case claimedSpeaker = "claimed_speaker"
        case supportingPoint = "supporting_point"
    }
}

struct VerificationReportDTO: Codable, Equatable {
    let overallStatus: String
    let sourcePinned: Bool
    let citationsVerifiedCount: Int
    let citationsTotalCount: Int
    let checks: [VerificationCheckDTO]
    let citationResults: [CitationResultDTO]
    let humanReviewQueue: [HumanReviewItemDTO]
    let escalationRecommendation: EscalationRecommendationDTO?

    enum CodingKeys: String, CodingKey {
        case overallStatus = "overall_status"
        case sourcePinned = "source_pinned"
        case citationsVerifiedCount = "citations_verified_count"
        case citationsTotalCount = "citations_total_count"
        case checks
        case citationResults = "citation_results"
        case humanReviewQueue = "human_review_queue"
        case escalationRecommendation = "escalation_recommendation"
    }

    var isPassed: Bool {
        overallStatus.hasPrefix("PASS")
    }
}

struct VerificationCheckDTO: Codable, Equatable, Identifiable {
    var id: String { check }
    let check: String
    let passed: Bool
    let status: String
    let findings: [String]
}

struct CitationResultDTO: Codable, Equatable, Identifiable {
    var id: String { "\(index)-\(claimedPage)" }
    let index: Int
    let quote: String
    let claimedPage: Int
    let claimedSection: String
    let claimedSpeaker: String
    let status: String
    let reason: String?

    var verified: Bool {
        status.uppercased() == "VERIFIED"
    }

    enum CodingKeys: String, CodingKey {
        case index
        case quote
        case claimedPage = "claimed_page"
        case claimedSection = "claimed_section"
        case claimedSpeaker = "claimed_speaker"
        case status
        case reason
    }
}

struct HumanReviewItemDTO: Codable, Equatable, Identifiable {
    var id: String { reviewId }
    let reviewId: String
    let area: String
    let prompt: String
    let status: String?

    enum CodingKeys: String, CodingKey {
        case reviewId = "review_id"
        case area
        case prompt
        case status
    }
}

struct EscalationRecommendationDTO: Codable, Equatable {
    let recommended: Bool?
    let currentEngine: String?
    let targetEngine: String?
    let triggerCount: Int?
    let reasons: [String]?
    let message: String?

    enum CodingKeys: String, CodingKey {
        case recommended
        case currentEngine = "current_engine"
        case targetEngine = "target_engine"
        case triggerCount = "trigger_count"
        case reasons
        case message
    }
}

struct TeachingSessionDTO: Codable, Equatable {
    let sessionId: String
    let overview: String
    let controllingPrinciples: [String]
    let sourceWalkthrough: [String]
    let uncertaintiesToVerify: [String]
    let socraticQuestions: [SocraticQuestionDTO]

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case overview
        case controllingPrinciples = "controlling_principles"
        case sourceWalkthrough = "source_walkthrough"
        case uncertaintiesToVerify = "uncertainties_to_verify"
        case socraticQuestions = "socratic_questions"
    }
}

struct SocraticQuestionDTO: Codable, Equatable, Identifiable {
    var id: String { questionId }
    let questionId: String
    let stage: String
    let prompt: String
    let expectedConcepts: [String]
    let anchorPage: Int
    let anchorSection: String
    let modelGuidance: String

    enum CodingKeys: String, CodingKey {
        case questionId = "question_id"
        case stage
        case prompt
        case expectedConcepts = "expected_concepts"
        case anchorPage = "anchor_page"
        case anchorSection = "anchor_section"
        case modelGuidance = "model_guidance"
    }
}

struct SocraticHistoryEntry: Codable, Equatable, Identifiable {
    var id: String { "\(questionId)-\(timestamp)" }
    let timestamp: String
    let questionId: String
    let stage: String
    let studentAnswer: String
    let evaluation: SocraticEvaluationDTO

    enum CodingKeys: String, CodingKey {
        case timestamp
        case questionId = "question_id"
        case stage
        case studentAnswer = "student_answer"
        case evaluation
    }
}

struct SocraticEvaluationDTO: Codable, Equatable {
    let questionId: String
    let stage: String
    let verdict: String
    let conceptCoverage: Double
    let matchedConcepts: [String]
    let missedConcepts: [String]
    let anchorPage: Int
    let anchorSection: String
    let feedback: String
    let modelGuidance: String

    enum CodingKeys: String, CodingKey {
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
