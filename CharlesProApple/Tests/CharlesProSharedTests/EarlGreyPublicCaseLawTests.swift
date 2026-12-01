import CharlesProShared
import Foundation
import PDFKit
import Testing

@Suite("Milestone — Public Reporter Case Law, Earl Grey Workspace & Multimodal Prep")
@MainActor
struct EarlGreyPublicCaseLawTests {

    @Test("CourtListener search, cluster/opinion fetch, and CoreGraphics PDF rendering import into Case Desk with provenance")
    func courtListenerPullAndPDFImport() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersCourtListener-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Token cl-test-token")

            if url.path.hasSuffix("/search") || url.path.hasSuffix("/search/") {
                let searchJSON = """
                {
                  "results": [
                    {
                      "cluster_id": 1001,
                      "caseName": "Palsgraf v. Long Island R. Co.",
                      "citation": ["248 N.Y. 339", "162 N.E. 99"],
                      "court": "Court of Appeals of New York",
                      "dateFiled": "1928-05-29",
                      "snippet": "<p>The <b>risk</b> reasonably to be perceived defines the duty to be obeyed.</p>",
                      "absolute_url": "/opinion/1001/palsgraf-v-long-island-r-co/",
                      "opinions": [{"id": 2001}]
                    }
                  ]
                }
                """
                return (Data(searchJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }

            if url.path.hasSuffix("/clusters/1001") || url.path.hasSuffix("/clusters/1001/") {
                let clusterJSON = """
                {
                  "case_name": "Palsgraf v. Long Island R. Co.",
                  "date_filed": "1928-05-29",
                  "judges": "Cardozo, C.J.; Andrews, J.",
                  "absolute_url": "/opinion/1001/palsgraf-v-long-island-r-co/",
                  "citations": [{"volume": 248, "reporter": "N.Y.", "page": "339"}],
                  "sub_opinions": ["https://www.courtlistener.com/api/rest/v4/opinions/2001/"]
                }
                """
                return (Data(clusterJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }

            if url.path.hasSuffix("/opinions/2001") || url.path.hasSuffix("/opinions/2001/") {
                let opinionJSON = """
                {
                  "type": "020lead",
                  "author_str": "Cardozo, C.J.",
                  "html_with_citations": "<p>Plaintiff was standing on a platform of defendant&rsquo;s railroad after buying a ticket to go to Rockaway Beach.</p><p>The risk reasonably to be perceived defines the duty to be obeyed, and risk imports relation.</p>"
                }
                """
                return (Data(opinionJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }

            return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialWorkspacePolicy: .studyOnly,
            initialCourtListenerToken: "cl-test-token"
        )

        await store.searchPublicCaseLaw(query: "Palsgraf")
        #expect(store.caseLawError == nil)
        #expect(store.caseLawSearchResults.count == 1)

        let first = try #require(store.caseLawSearchResults.first)
        let imported = await store.importPublicCaseLawResult(first, subjectTag: "Torts")
        let brief = try #require(imported)

        #expect(brief.document.title == "Palsgraf v. Long Island R. Co.")
        #expect(brief.document.citation == "248 N.Y. 339")
        #expect(brief.document.courtName == "Court of Appeals of New York")
        #expect(brief.document.decisionDate == "1928-05-29")
        #expect(brief.document.sourceOrigin == "CourtListener")
        #expect(brief.document.sourceURL == "https://www.courtlistener.com/opinion/1001/palsgraf-v-long-island-r-co/")
        #expect(brief.document.hasSelectableTextLayer == true)

        let chunks = PDFChunkExtractor.extractChunks(from: store.pdfURL(for: brief))
        #expect(!chunks.isEmpty)
        #expect(chunks.map(\.text).joined(separator: " ").contains("defines the duty to be obeyed"))
    }

    @Test("CourtListener handles missing token and HTTP 429 rate limits cleanly")
    func courtListenerAuthAndRateLimitErrors() async {
        let loader: CourtListenerClient.RequestLoader = { req in
            let url = req.url!
            let headers = ["Retry-After": "12"]
            return (Data(), HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: headers)!)
        }

        await #expect(throws: Error.self) {
            _ = try await CourtListenerClient.searchOpinions(query: "Palsgraf", token: "", requestLoader: loader)
        }

        do {
            _ = try await CourtListenerClient.searchOpinions(query: "Palsgraf", token: "cl-token", requestLoader: loader)
            Issue.record("Expected 429 error")
        } catch {
            #expect(error.localizedDescription.contains("429"))
            #expect(error.localizedDescription.contains("12s"))
        }
    }

    @Test("Earl Grey breakdown parses speaking_points and counterarguments for seminar prep")
    func earlGreyBreakdownParsesSpeakingPoints() {
        let chunks = PDFChunkExtractor.extractChunks(fromPages: [
            (0, "The risk reasonably to be perceived defines the duty to be obeyed, and risk imports relation.")
        ])
        let rawJSON = """
        {
          "overview": "Cardozo limits negligence duty to foreseeable plaintiffs in the zone of danger.",
          "speaking_points": [
            "Lead with the core tension: Cardozo asks whether the plaintiff was foreseeable, while Andrews treats negligence as a duty to the world.",
            "Explain the facts cleanly: a railroad guard pushed a passenger carrying unmarked fireworks, triggering a blast that toppled scales onto Mrs. Palsgraf."
          ],
          "counterarguments": [
            "Andrews's dissent argues proximate cause—not relational duty—should limit liability."
          ],
          "steps": {
            "rule": "Negligence requires a duty owed to the particular foreseeable plaintiff."
          },
          "cited_chunks": [
            {
              "step": "rule",
              "chunk_id": "P1-C1",
              "page": 1,
              "speaker": "Majority",
              "quote": "The risk reasonably to be perceived defines the duty to be obeyed",
              "supporting_point": "Defines relational duty"
            }
          ]
        }
        """

        let result = SterlingChunkVerifier.verify(rawResponse: rawJSON, chunks: chunks, engineLabel: "Earl Grey (HP OMEN)")
        #expect(result.speakingPoints?.count == 2)
        #expect(result.counterarguments?.count == 1)
        #expect(result.verifiedChunkCount == 1)
    }

    @Test("Persistent Earl Grey conversations preserve multi-turn history across store reload and send prior turns")
    func persistentConversationsSurviveReloadAndSendHistory() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersEarlConv-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "ChambersConvDefaults-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        final class MessageCountBox: @unchecked Sendable {
            var counts: [Int] = []
        }
        let box = MessageCountBox()

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path == "/api/models" {
                return (Data(#"{"data":[{"id":"charles---law-assistant"}]}"#.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if url.path == "/v1/models" {
                return (Data("<html>Open WebUI</html>".utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if let body = req.httpBody,
               let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
               let msgs = obj["messages"] as? [[String: Any]] {
                box.counts.append(msgs.count)
            }
            let reply = #"{"choices":[{"message":{"content":"Duty requires foreseeable risk to the plaintiff."}}]}"#
            return (Data(reply.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let config = CharlesProEndpointConfig(selectedBackend: .omen, omenURL: "https://omen.local", bearerToken: "sk-test")
        let store1 = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: tempDir, initialConfig: config, userDefaults: defaults)

        await store1.sendDirectAsk("What is the holding of Palsgraf?")
        await store1.sendDirectAsk("How would I explain that in class?")

        #expect(store1.directMessages.count == 4)
        #expect(box.counts == [2, 4]) // Turn 1: system+user (2); Turn 2: system+user1+assistant1+user2 (4)
        #expect(store1.conversations.count == 1)

        // Relaunch store pointing at same sessionsDirectory & UserDefaults
        let store2 = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: tempDir, initialConfig: config, userDefaults: defaults)
        #expect(store2.conversations.count == 1)
        #expect(store2.directMessages.count == 4)
        #expect(store2.directMessages.first?.text == "What is the holding of Palsgraf?")
    }

    @Test("Multimodal schedule screenshot extraction parses courses, requires approval, and obeys STRICT_NO_AI")
    func multimodalScheduleExtractionAndStrictNoAI() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersSchedule-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        final class Spy: @unchecked Sendable {
            var sawImageURL = false
            var callCount = 0
        }
        let spy = Spy()

        let loader: CharlesProMobileStore.RequestLoader = { req in
            spy.callCount += 1
            let url = req.url!
            if url.path == "/v1/models" {
                return (Data(#"{"data":[{"id":"qwen3-vl"}]}"#.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if let body = req.httpBody,
               let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
               let msgs = obj["messages"] as? [[String: Any]],
               let content = msgs.last?["content"] as? [[String: Any]] {
                spy.sawImageURL = content.contains { ($0["type"] as? String) == "image_url" }
            }
            let inner = #"{"courses":[{"course_name":"Legal Writing","course_code":"PLAW 202","days":"Tue / Thu","start_time":"1:00 PM","end_time":"2:15 PM","location":"Hall 3B","delivery_format":"In-Person","uncertainty_note":""}]}"#
            let resp = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": inner]]]])
            return (resp, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        // 1. STRICT_NO_AI blocks extraction with 0 network calls
        let strictStore = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(selectedBackend: .omen, omenURL: "https://omen.local"),
            initialWorkspacePolicy: .strictNoAI
        )
        strictStore.attachImage(Data([0xFF, 0xD8, 0xFF]), label: "Schedule.jpg")
        await strictStore.extractScheduleFromAttachedImage()
        #expect(spy.callCount == 0)
        #expect(strictStore.errorMessage?.contains("STRICT_NO_AI") == true)

        // 2. STUDY_ONLY sends multimodal image_url and stages pending review without auto-saving
        let studyStore = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(selectedBackend: .omen, omenURL: "https://omen.local"),
            initialWorkspacePolicy: .studyOnly
        )
        studyStore.attachImage(Data([0xFF, 0xD8, 0xFF]), label: "Schedule.jpg")
        await studyStore.extractScheduleFromAttachedImage()
        #expect(spy.sawImageURL == true)
        #expect(studyStore.pendingScheduleReviewCourses?.count == 1)
        #expect(studyStore.savedScheduleCourses.isEmpty) // Requires user approval first!

        let approved = try #require(studyStore.pendingScheduleReviewCourses)
        studyStore.saveApprovedSchedule(approved)
        #expect(studyStore.savedScheduleCourses.count == 1)
        #expect(studyStore.pendingScheduleReviewCourses == nil)

        // Verify schedule survives reload
        let reloaded = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: tempDir, initialWorkspacePolicy: .studyOnly)
        #expect(reloaded.savedScheduleCourses.first?.courseName == "Legal Writing")
    }
}
