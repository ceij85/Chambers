import Foundation

// MARK: - Academic Integrity Policy Gate (Chambers / CharlesProShared)
// Mirrors charles_pro/models.py and charles_pro/workflow.py fail-closed syllabus guardrails.

public enum CoursePolicyMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case studyOnly = "STUDY_ONLY"
    case permittedWithDisclosure = "PERMITTED_WITH_DISCLOSURE"
    case strictNoAI = "STRICT_NO_AI"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .studyOnly: return "Study Only"
        case .permittedWithDisclosure: return "Permitted + Disclosure"
        case .strictNoAI: return "Strict No AI (Assignment Lockout)"
        }
    }

    public var shortLabel: String {
        switch self {
        case .studyOnly: return "STUDY ONLY"
        case .permittedWithDisclosure: return "PERMITTED + DISCLOSURE"
        case .strictNoAI: return "STRICT NO AI"
        }
    }

    public var guidance: String {
        switch self {
        case .studyOnly:
            return "Personal comprehension & exam prep. AI assistance permitted for study."
        case .permittedWithDisclosure:
            return "Syllabus permits AI assistance with explicit disclosure and verification."
        case .strictNoAI:
            return "Blocks all new AI inference, Socratic evaluation, and hypothetical generation. Offline reading and manual notes remain available."
        }
    }

    /// Parses a persisted policy string. Empty/missing values fall back to `fallback`,
    /// while unrecognized non-empty values fail closed to `.strictNoAI`.
    public static func parse(_ raw: String?, fallback: CoursePolicyMode = .studyOnly) -> CoursePolicyMode {
        guard let raw else { return fallback }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if normalized.isEmpty {
            return fallback
        }
        return CoursePolicyMode(rawValue: normalized) ?? .strictNoAI
    }
}

public enum CoursePolicyAction: String, Sendable {
    case caseAnalysis = "case_analysis_and_teaching"
    case directAsk = "direct_ask"
    case socraticEvaluation = "socratic_evaluation"
    case hypotheticalGeneration = "hypothetical_generation"
    case manualNoteSave = "manual_note_save"
    case offlineViewing = "offline_viewing"

    public var requiresAI: Bool {
        switch self {
        case .caseAnalysis, .directAsk, .socraticEvaluation, .hypotheticalGeneration:
            return true
        case .manualNoteSave, .offlineViewing:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .caseAnalysis: return "Case analysis (Do → Teach)"
        case .directAsk: return "Ask Charles Directly"
        case .socraticEvaluation: return "Socratic evaluation"
        case .hypotheticalGeneration: return "Fresh hypothetical generation"
        case .manualNoteSave: return "Manual note saving"
        case .offlineViewing: return "Offline record viewing"
        }
    }
}

public enum CoursePolicySource: String, Equatable, Sendable {
    case activeRecord = "active_record"
    case workspaceSelection = "workspace_selection"
}

public struct CoursePolicyDecision: Equatable, Sendable {
    public let isAllowed: Bool
    public let effectivePolicy: CoursePolicyMode
    public let policySource: CoursePolicySource
    public let action: CoursePolicyAction
    public let blockedMessage: String?

    public init(
        isAllowed: Bool,
        effectivePolicy: CoursePolicyMode,
        policySource: CoursePolicySource,
        action: CoursePolicyAction,
        blockedMessage: String?
    ) {
        self.isAllowed = isAllowed
        self.effectivePolicy = effectivePolicy
        self.policySource = policySource
        self.action = action
        self.blockedMessage = blockedMessage
    }
}

public enum CoursePolicyGate {
    /// Resolves which policy governs an action.
    /// An active record's course policy always governs case-associated actions.
    /// Actions without an active case use the explicitly selected workspace policy.
    public static func resolveEffectivePolicy(
        activeRecordPolicyRaw: String?,
        workspacePolicy: CoursePolicyMode,
        isCaseAssociated: Bool
    ) -> (policy: CoursePolicyMode, source: CoursePolicySource) {
        if isCaseAssociated {
            let resolved = CoursePolicyMode.parse(activeRecordPolicyRaw, fallback: workspacePolicy)
            return (resolved, .activeRecord)
        }
        return (workspacePolicy, .workspaceSelection)
    }

    /// Evaluates whether an action is permitted under the governing course policy.
    /// Never infers permission from remote host reachability.
    public static func evaluate(
        action: CoursePolicyAction,
        activeRecordPolicyRaw: String?,
        workspacePolicy: CoursePolicyMode,
        isCaseAssociated: Bool,
        contextLabel: String? = nil
    ) -> CoursePolicyDecision {
        let (effectivePolicy, source) = resolveEffectivePolicy(
            activeRecordPolicyRaw: activeRecordPolicyRaw,
            workspacePolicy: workspacePolicy,
            isCaseAssociated: isCaseAssociated
        )

        if !action.requiresAI || effectivePolicy != .strictNoAI {
            return CoursePolicyDecision(
                isAllowed: true,
                effectivePolicy: effectivePolicy,
                policySource: source,
                action: action,
                blockedMessage: nil
            )
        }

        let scopeText: String
        if source == .activeRecord, let label = contextLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
            scopeText = "active case \"\(label)\""
        } else if source == .activeRecord {
            scopeText = "the active case record"
        } else if let label = contextLabel?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
            scopeText = "workspace policy (\(label))"
        } else {
            scopeText = "the current workspace policy"
        }

        let message = "POLICY LOCKOUT (STRICT_NO_AI): \(action.displayName) is blocked for \(scopeText). Offline reading, direct source review, and manual notes remain available."
        return CoursePolicyDecision(
            isAllowed: false,
            effectivePolicy: effectivePolicy,
            policySource: source,
            action: action,
            blockedMessage: message
        )
    }
}
