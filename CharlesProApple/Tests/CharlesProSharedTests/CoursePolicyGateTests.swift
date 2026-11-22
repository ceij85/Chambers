import CharlesProShared
import Foundation
import Testing

private final class RequestSpy: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return requests.count
    }

    func record(_ request: URLRequest) {
        lock.lock()
        defer { lock.unlock() }
        requests.append(request)
    }
}

@Suite("Academic Integrity Policy Parity (Mobile)")
@MainActor
struct CoursePolicyGateTests {
    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProPolicyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func makeSampleRecordJSON(
        recordId: String = "vance_test_01",
        policyMode: String? = "STRICT_NO_AI",
        includeLegacyOmittedFields: Bool = false
    ) throws -> Data {
        let existingEval: [String: Any] = [
            "question_id": "Q1",
            "stage": "FACTS",
            "verdict": "SOLID_FOUNDATION",
            "concept_coverage": 1.0,
            "matched_concepts": ["duty"],
            "missed_concepts": [],
            "anchor_page": 104,
            "anchor_section": "MAJORITY",
            "feedback": "Prior saved feedback.",
            "model_guidance": "Identify the relational duty standard."
        ]
        let existingHistory: [[String: Any]] = [
            [
                "timestamp": "2026-11-20T12:00:00Z",
                "question_id": "Q1",
                "stage": "FACTS",
                "student_answer": "Prior saved answer.",
                "evaluation": existingEval
            ]
        ]

        var dict: [String: Any] = [
            "record_id": recordId,
            "created_at": "2026-11-22T09:00:00Z",
            "course_name": "1L Torts",
            "source_title": "Vance v. Midland Rail Transit Co.",
            "source_sha256": "abc123def4567890",
            "analysis": [
                "case_id": "vance",
                "case_title": "Vance v. Midland Rail Transit Co.",
                "source_sha256": "abc123def4567890",
                "engine_used": "offline-structured",
                "irac": [
                    "facts": "Plaintiff injured on platform.",
                    "issue": "Whether duty extends to unforeseeable plaintiffs.",
                    "rule": "Duty is bounded by foreseeable risk.",
                    "application": "Applied to platform facts.",
                    "conclusion": "No duty owed."
                ],
                "verified_facts": ["Plaintiff stood on the platform."],
                "inferences": ["Foreseeability governs duty."],
                "uncertainties": ["Exact distance unstated."],
                "citations": [],
                "external_citations": []
            ],
            "verification": [
                "overall_status": "PASS_DETERMINISTIC_PENDING_HUMAN_REVIEW",
                "source_pinned": true,
                "citations_verified_count": 1,
                "citations_total_count": 1,
                "checks": [],
                "citation_results": [],
                "human_review_queue": []
            ],
            "teaching_session": [
                "session_id": "sess_01",
                "overview": "Relational duty overview.",
                "controlling_principles": ["Risk reasonably to be perceived defines the duty."],
                "source_walkthrough": [],
                "uncertainties_to_verify": [],
                "socratic_questions": [
                    [
                        "question_id": "Q1",
                        "stage": "RULE",
                        "prompt": "What defines the scope of duty?",
                        "expected_concepts": ["foreseeable", "duty"],
                        "anchor_page": 104,
                        "anchor_section": "MAJORITY",
                        "model_guidance": "Explain relational duty and foreseeability."
                    ]
                ]
            ]
        ]

        if !includeLegacyOmittedFields {
            if let policyMode {
                dict["policy_mode"] = policyMode
            }
            dict["review_completed"] = false
            dict["socratic_history"] = existingHistory
            dict["student_notes"] = "Initial note."
        }

        return try JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys])
    }

    private func makeReachableSpyLoader(_ spy: RequestSpy) -> CharlesProMobileStore.RequestLoader {
        return { req in
            spy.record(req)
            let url = req.url!
            if url.path.hasSuffix("/v1/models") {
                let body = #"{"data":[{"id":"Qwen3-30B-A3B-MLX-4bit"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let replyJSON = #"{"choices":[{"message":{"content":"{\"prompt\":\"Fresh hypo prompt\",\"expected_concepts\":[\"duty\"],\"anchor_page\":104,\"model_guidance\":\"Apply duty.\"}"}}]}"#
            return (Data(replyJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test("STRICT_NO_AI blocks all mobile AI entry points with zero HTTP requests and preserves Socratic history")
    func strictNoAIBlocksAllMobileEntryPointsWithZeroRequests() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let jsonData = try makeSampleRecordJSON(recordId: "strict_case", policyMode: "STRICT_NO_AI")
        try jsonData.write(to: dir.appendingPathComponent("strict_case.json"))

        let spy = RequestSpy()
        let config = CharlesProEndpointConfig(
            primaryURL: "https://primary.local",
            fallbackURL: "https://fallback.local"
        )
        // Even if workspace policy is STUDY_ONLY, active record's STRICT_NO_AI MUST govern.
        let store = CharlesProMobileStore(
            requestLoader: makeReachableSpyLoader(spy),
            sessionsDirectory: dir,
            initialConfig: config,
            initialWorkspacePolicy: .studyOnly
        )

        #expect(store.selectedRecord?.recordId == "strict_case")
        let originalHistory = store.selectedRecord?.socraticHistory ?? []
        let originalQuestionCount = store.selectedRecord?.teachingSession.socraticQuestions.count ?? 0
        #expect(originalHistory.count == 1)

        // 1. sendDirectAsk (case-associated)
        store.includeActiveCaseContext = true
        await store.sendDirectAsk("Summarize the holding")
        #expect(spy.count == 0)
        #expect(store.directMessages.isEmpty)
        #expect(store.errorMessage?.contains("STRICT_NO_AI") == true)

        // 2. submitChallengeAnswer
        let q = try #require(store.selectedRecord?.teachingSession.socraticQuestions.first)
        store.challengeDrafts[q.questionId] = "Duty is bounded by foreseeable risk."
        await store.submitChallengeAnswer(for: q)
        #expect(spy.count == 0)
        #expect(store.selectedRecord?.socraticHistory == originalHistory)
        #expect(store.challengeFeedback[q.questionId] == nil)
        #expect(store.errorMessage?.contains("STRICT_NO_AI") == true)

        // 3. generateFreshHypothetical
        await store.generateFreshHypothetical()
        #expect(spy.count == 0)
        #expect(store.selectedRecord?.teachingSession.socraticQuestions.count == originalQuestionCount)
        #expect(store.errorMessage?.contains("STRICT_NO_AI") == true)

        // 4. Workspace STRICT_NO_AI blocks non-case-associated sendDirectAsk with zero HTTP requests
        store.includeActiveCaseContext = false
        store.setWorkspacePolicy(.strictNoAI)
        await store.sendDirectAsk("General tort question without case")
        #expect(spy.count == 0)
        #expect(store.directMessages.isEmpty)
        #expect(store.errorMessage?.contains("STRICT_NO_AI") == true)
    }

    @Test("Manually entered notes can be saved under STRICT_NO_AI and persist offline")
    func manualNotesAllowedUnderStrictNoAI() throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let jsonData = try makeSampleRecordJSON(recordId: "strict_notes", policyMode: "STRICT_NO_AI")
        try jsonData.write(to: dir.appendingPathComponent("strict_notes.json"))

        let spy = RequestSpy()
        let store = CharlesProMobileStore(
            requestLoader: makeReachableSpyLoader(spy),
            sessionsDirectory: dir,
            initialConfig: CharlesProEndpointConfig(primaryURL: "https://primary.local"),
            initialWorkspacePolicy: .strictNoAI
        )

        store.updateStudentNotes("My independent reading takeaway on relational duty.", for: "strict_notes")
        #expect(spy.count == 0)
        #expect(store.selectedRecord?.studentNotes == "My independent reading takeaway on relational duty.")

        // Reload from disk to verify persistence
        let reloaded = CharlesProMobileStore(
            requestLoader: makeReachableSpyLoader(spy),
            sessionsDirectory: dir,
            initialConfig: CharlesProEndpointConfig(),
            initialWorkspacePolicy: .strictNoAI
        )
        #expect(reloaded.selectedRecord?.studentNotes == "My independent reading takeaway on relational duty.")
        #expect(reloaded.selectedRecord?.analysis.irac["rule"] == "Duty is bounded by foreseeable risk.")
    }

    @Test("Both study-permitted modes retain authorized AI operations")
    func studyPermittedModesAllowAuthorizedOperations() async throws {
        for mode in [CoursePolicyMode.studyOnly, CoursePolicyMode.permittedWithDisclosure] {
            let dir = try makeTempDir()
            defer { try? FileManager.default.removeItem(at: dir) }

            let jsonData = try makeSampleRecordJSON(recordId: "allowed_\(mode.rawValue)", policyMode: mode.rawValue)
            try jsonData.write(to: dir.appendingPathComponent("allowed_\(mode.rawValue).json"))

            let spy = RequestSpy()
            let store = CharlesProMobileStore(
                requestLoader: makeReachableSpyLoader(spy),
                sessionsDirectory: dir,
                initialConfig: CharlesProEndpointConfig(
                    primaryURL: "https://primary.local",
                    fallbackURL: "https://fallback.local"
                ),
                initialWorkspacePolicy: mode
            )

            await store.sendDirectAsk("Explain the rule.")
            #expect(spy.count > 0)
            #expect(store.directMessages.count == 2)
            #expect(store.errorMessage == nil)

            let q = try #require(store.selectedRecord?.teachingSession.socraticQuestions.first)
            store.challengeDrafts[q.questionId] = "Duty is defined by foreseeable risk."
            await store.submitChallengeAnswer(for: q)
            #expect(store.selectedRecord?.socraticHistory.count == 2)

            await store.generateFreshHypothetical()
            #expect(store.selectedRecord?.teachingSession.socraticQuestions.count == 2)
        }
    }

    @Test("Imported older legacy JSON sessions without policy_mode or student_notes remain readable")
    func legacyJSONSessionsRemainReadable() throws {
        let dir = try makeTempDir()
        let importDir = try makeTempDir()
        defer {
            try? FileManager.default.removeItem(at: dir)
            try? FileManager.default.removeItem(at: importDir)
        }

        let legacyData = try makeSampleRecordJSON(
            recordId: "legacy_01",
            policyMode: nil,
            includeLegacyOmittedFields: true
        )
        let legacyFile = importDir.appendingPathComponent("legacy_01.json")
        try legacyData.write(to: legacyFile)

        let spy = RequestSpy()
        let store = CharlesProMobileStore(
            requestLoader: makeReachableSpyLoader(spy),
            sessionsDirectory: dir,
            initialConfig: CharlesProEndpointConfig()
        )
        store.importSessionJSON(from: legacyFile)

        #expect(store.records.count == 1)
        #expect(store.selectedRecord?.recordId == "legacy_01")
        #expect(store.selectedRecord?.resolvedPolicyMode == .studyOnly)
        #expect(store.selectedRecord?.socraticHistory.isEmpty == true)
        #expect(store.selectedRecord?.studentNotes == nil)
        #expect(store.errorMessage == nil)
    }

    @Test("CoursePolicyGate fails closed on unrecognized policy strings and enforces precedence")
    func policyGatePrecedenceAndFailClosed() {
        let unknownDecision = CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: "UNKNOWN_CUSTOM_LOCK",
            workspacePolicy: .studyOnly,
            isCaseAssociated: true,
            contextLabel: "Test Case"
        )
        #expect(!unknownDecision.isAllowed)
        #expect(unknownDecision.effectivePolicy == .strictNoAI)

        let nonAIUnderStrict = CoursePolicyGate.evaluate(
            action: .manualNoteSave,
            activeRecordPolicyRaw: "STRICT_NO_AI",
            workspacePolicy: .strictNoAI,
            isCaseAssociated: true
        )
        #expect(nonAIUnderStrict.isAllowed)
    }
}
