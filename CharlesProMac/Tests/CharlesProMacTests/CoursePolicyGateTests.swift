import CharlesProMacCore
import Foundation
import Testing

@Suite("Academic Integrity Policy Gate (Mac Core)")
struct CoursePolicyGateTests {
    @Test("STRICT_NO_AI blocks every AI action with clear message while permitting notes and viewing")
    func strictNoAIBlocksAllAIActionsAndAllowsOfflineWork() {
        let aiActions: [CoursePolicyAction] = [
            .caseAnalysis,
            .directAsk,
            .socraticEvaluation,
            .hypotheticalGeneration
        ]

        for action in aiActions {
            let decision = CoursePolicyGate.evaluate(
                action: action,
                activeRecordPolicyRaw: CoursePolicyMode.strictNoAI.rawValue,
                workspacePolicy: .studyOnly,
                isCaseAssociated: true,
                contextLabel: "Vance v. Midland Rail"
            )
            #expect(!decision.isAllowed)
            #expect(decision.effectivePolicy == .strictNoAI)
            #expect(decision.policySource == .activeRecord)
            #expect(decision.blockedMessage?.contains("STRICT_NO_AI") == true)
            #expect(decision.blockedMessage?.contains("Vance v. Midland Rail") == true)
        }

        for nonAI in [CoursePolicyAction.manualNoteSave, CoursePolicyAction.offlineViewing] {
            let decision = CoursePolicyGate.evaluate(
                action: nonAI,
                activeRecordPolicyRaw: CoursePolicyMode.strictNoAI.rawValue,
                workspacePolicy: .strictNoAI,
                isCaseAssociated: true
            )
            #expect(decision.isAllowed)
            #expect(decision.blockedMessage == nil)
        }
    }

    @Test("Active record policy governs case-associated actions; workspace policy governs non-case actions")
    func precedenceBetweenActiveRecordAndWorkspacePolicy() {
        // Case-associated: active record STRICT_NO_AI overrides workspace STUDY_ONLY
        let caseBlocked = CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: "STRICT_NO_AI",
            workspacePolicy: .studyOnly,
            isCaseAssociated: true,
            contextLabel: "Graded Memo Case"
        )
        #expect(!caseBlocked.isAllowed)
        #expect(caseBlocked.policySource == .activeRecord)

        // Non-case-associated: workspace STRICT_NO_AI governs even if an active record is STUDY_ONLY
        let workspaceBlocked = CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: "STUDY_ONLY",
            workspacePolicy: .strictNoAI,
            isCaseAssociated: false,
            contextLabel: "LARC I"
        )
        #expect(!workspaceBlocked.isAllowed)
        #expect(workspaceBlocked.policySource == .workspaceSelection)
    }

    @Test("Both study-permitted modes retain authorized AI operations")
    func studyPermittedModesAllowAI() {
        for mode in [CoursePolicyMode.studyOnly, CoursePolicyMode.permittedWithDisclosure] {
            for action in [CoursePolicyAction.caseAnalysis, .directAsk, .socraticEvaluation, .hypotheticalGeneration] {
                let decision = CoursePolicyGate.evaluate(
                    action: action,
                    activeRecordPolicyRaw: mode.rawValue,
                    workspacePolicy: mode,
                    isCaseAssociated: true
                )
                #expect(decision.isAllowed)
                #expect(decision.effectivePolicy == mode)
                #expect(decision.blockedMessage == nil)
            }
        }
    }

    @Test("Unrecognized non-empty persisted policy strings fail closed to STRICT_NO_AI")
    func unrecognizedPolicyFailsClosed() {
        #expect(CoursePolicyMode.parse("UNKNOWN_POLICY", fallback: .studyOnly) == .strictNoAI)
        #expect(CoursePolicyMode.parse("", fallback: .studyOnly) == .studyOnly)
        #expect(CoursePolicyMode.parse(nil, fallback: .permittedWithDisclosure) == .permittedWithDisclosure)
    }
}
