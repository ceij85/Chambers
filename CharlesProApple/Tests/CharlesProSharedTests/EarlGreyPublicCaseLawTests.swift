import CharlesProShared
import Foundation
import PDFKit
import Testing

@Suite("Milestone — Zero-Key Public Reporters, Web Capture, Earl Grey Workspace & Multimodal Prep")
@MainActor
struct EarlGreyPublicCaseLawTests {

    @Test("Parses reporter citations accurately for zero-key Harvard Case.law archive")
    func parsesCitationsCleanly() {
        let ny = PublicReporterClient.parseCitation("248 N.Y. 339")
        #expect(ny?.volume == "248")
        #expect(ny?.reporterSlug == "ny")
        #expect(ny?.page == "339")

        let us = PublicReporterClient.parseCitation("347 U.S. 483")
        #expect(us?.volume == "347")
        #expect(us?.reporterSlug == "us")
        #expect(us?.page == "483")

        let fed = PublicReporterClient.parseCitation("99 F.3d 123")
        #expect(fed?.volume == "99")
        #expect(fed?.reporterSlug == "f3d")
        #expect(fed?.page == "123")

        #expect(PublicReporterClient.parseCitation("Marbury v. Madison") == nil)
    }

    @Test("Harvard Case.law citation pull renders selectable-text PDF with provenance and zero API keys")
    func harvardCAPCitationPullAndPDFImport() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersCAP-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            #expect(req.value(forHTTPHeaderField: "Authorization") == nil)

            if url.host == "static.case.law" && url.path.hasSuffix("/ny/248/cases/0339-01.json") {
                let capJSON = """
                {
                  "id": 9991,
                  "name_abbreviation": "Palsgraf v. Long Island Railroad",
                  "decision_date": "1928-05-29",
                  "citations": [{"type": "official", "cite": "248 N.Y. 339"}],
                  "court": {"name": "New York Court of Appeals"},
                  "casebody": {
                    "judges": ["Cardozo, C.J.", "Andrews, J."],
                    "opinions": [
                      {
                        "type": "majority",
                        "author": "Cardozo, C.J.",
                        "text": "The risk reasonably to be perceived defines the duty to be obeyed, and risk imports relation."
                      },
                      {
                        "type": "dissent",
                        "author": "Andrews, J.",
                        "text": "Every one owes to the world at large the duty of refraining from those acts that may unreasonably threaten the safety of others."
                      }
                    ]
                  }
                }
                """
                return (Data(capJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }

            if url.host == "www.loc.gov" {
                let emptyLOC = #"{"results":[]}"#
                return (Data(emptyLOC.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }

            return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialWorkspacePolicy: .studyOnly
        )

        await store.searchPublicCaseLaw(query: "248 N.Y. 339")
        #expect(store.caseLawError == nil)
        #expect(store.caseLawSearchResults.count == 1)

        let first = try #require(store.caseLawSearchResults.first)
        #expect(first.source == .harvardCAP)

        let imported = await store.importPublicCaseLawResult(first, subjectTag: "Torts")
        let brief = try #require(imported)

        #expect(brief.document.title == "Palsgraf v. Long Island Railroad")
        #expect(brief.document.citation == "248 N.Y. 339")
        #expect(brief.document.courtName == "New York Court of Appeals")
        #expect(brief.document.decisionDate == "1928-05-29")
        #expect(brief.document.sourceOrigin == PublicReporterSource.harvardCAP.rawValue)
        #expect(brief.document.hasSelectableTextLayer == true)

        let chunks = PDFChunkExtractor.extractChunks(from: store.pdfURL(for: brief))
        #expect(!chunks.isEmpty)
        #expect(chunks.map(\.text).joined(separator: " ").contains("defines the duty to be obeyed"))
    }

    @Test("Library of Congress U.S. Reports search and web-captured opinion import work without API keys")
    func libraryOfCongressAndWebCaptureImport() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersLOC-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sampleOpinion = PublicOpinionDocument(
            caseName: "Marbury v. Madison",
            citation: "5 U.S. 137",
            court: "Supreme Court of the United States",
            decisionDate: "1803",
            sourceURL: "https://www.loc.gov/item/usrep005137/",
            sections: [PublicOpinionSection(roleLabel: "Majority", text: "It is emphatically the province and duty of the judicial department to say what the law is.")],
            attributionNotice: "Public domain."
        )
        let samplePDFBytes = try OpinionPDFRenderer.renderPDF(from: sampleOpinion)

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.host == "www.loc.gov" {
                let locJSON = """
                {
                  "results": [
                    {
                      "title": "U.S. Reports: Marbury v. Madison, 5 U.S. (1 Cranch) 137 (1803).",
                      "date": "1803",
                      "url": "https://www.loc.gov/item/usrep005137/",
                      "description": ["Supreme Court of the United States"],
                      "resources": [{"pdf": "https://tile.loc.gov/usrep005137.pdf"}]
                    }
                  ]
                }
                """
                return (Data(locJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if url.host == "tile.loc.gov" {
                return (samplePDFBytes, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialWorkspacePolicy: .studyOnly
        )

        await store.searchPublicCaseLaw(query: "Marbury v. Madison")
        #expect(store.caseLawSearchResults.count == 1)
        let first = try #require(store.caseLawSearchResults.first)
        #expect(first.source == .libraryOfCongress)

        let imported = try #require(await store.importPublicCaseLawResult(first))
        #expect(imported.document.sourceOrigin == PublicReporterSource.libraryOfCongress.rawValue)
        #expect(imported.document.pageCount >= 1)

        // Also verify browser capture import
        let webImported = try #require(
            store.importCapturedWebOpinionPDF(
                samplePDFBytes,
                title: "Hadley v. Baxendale",
                sourceURL: "https://www.law.cornell.edu/example"
            )
        )
        #expect(webImported.document.sourceOrigin == PublicReporterSource.webCapture.rawValue)
        #expect(webImported.document.sourceURL == "https://www.law.cornell.edu/example")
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
        #expect(box.counts == [2, 4])
        #expect(store1.conversations.count == 1)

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
        #expect(studyStore.savedScheduleCourses.isEmpty)

        let approved = try #require(studyStore.pendingScheduleReviewCourses)
        studyStore.saveApprovedSchedule(approved)
        #expect(studyStore.savedScheduleCourses.count == 1)
        #expect(studyStore.pendingScheduleReviewCourses == nil)

        let reloaded = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: tempDir, initialWorkspacePolicy: .studyOnly)
        #expect(reloaded.savedScheduleCourses.first?.courseName == "Legal Writing")
    }

    @Test("Balanced chunk selection preserves opening pages and dissent within compact 16-chunk budget")
    func balancedChunkSelectionPreservesDissent() {
        var chunks: [PDFPageChunk] = []
        for i in 1...30 {
            let hint: PDFChunkSectionHint = (i == 28 || i == 29) ? .dissent : .majority
            chunks.append(PDFPageChunk(chunkId: "P\(i)-C1", pageNumber: i, pageIndex: i - 1, sectionHint: hint, text: "Paragraph \(i)"))
        }
        let balanced = PDFChunkExtractor.balanceChunks(chunks, maxTotalChunks: 16)
        #expect(balanced.count == 16)
        #expect(balanced.contains { $0.pageNumber == 1 })
        #expect(balanced.contains { $0.sectionHint == .dissent })
    }

    @Test("LSAT generator parser validates 5-choice questions and Zen closed-loop persistence round-trips")
    func lsatGeneratorAndZenLoopPersistence() throws {
        let rawLSAT = """
        ```json
        {
          "type": "Flaw",
          "difficulty": "Challenge",
          "stimulus": "Every senator who voted for the bill is a lawyer. Pat is a lawyer. Therefore, Pat voted for the bill.",
          "stem": "The reasoning in the argument is most vulnerable to criticism because it:",
          "choices": [
            "Treats a necessary condition as sufficient",
            "Relies on an unrepresentative sample",
            "Appeals to an unqualified authority",
            "Confuses correlation with causation",
            "Equivocates on a key legal term"
          ],
          "answer_index": 0,
          "explanations": ["Correct: reversing conditional logic.", "Incorrect.", "Incorrect.", "Incorrect.", "Incorrect."]
        }
        ```
        """
        let parsed = LSATBankLoader.parseGeneratedQuestion(from: rawLSAT, fallbackType: "Flaw", fallbackDifficulty: "Challenge")
        let q = try #require(parsed)
        #expect(q.choices.count == 5)
        #expect(q.answerIndex == 0)
        #expect(q.type == "Flaw")

        let tempFile = FileManager.default.temporaryDirectory.appendingPathComponent("ZenLoopTest-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempFile) }

        let loop = ZenClosedLoopRecord(
            stoppedAt: "Finished Cardozo majority on p. 4",
            nextMicroStep: "Read Andrews dissent p. 5 and pin 1 quote",
            parkedThought: "Email registrar about transcript",
            focusMinutes: 25,
            refocusCount: 1
        )
        ZenLoopPersistence.saveLoops([loop], to: tempFile)
        let loaded = ZenLoopPersistence.loadLoops(from: tempFile)
        #expect(loaded.count == 1)
        #expect(loaded.first?.nextMicroStep == "Read Andrews dissent p. 5 and pin 1 quote")
        #expect(InferenceHostBackend.omen.label == "Primary AI Server")
        #expect(ChambersBackdropStyle.darkArchivalPaper.isPaperSurface == true)
        #expect(ChambersBackdropStyle.darkArchivalPaper.prefersLightAppearance == false)
        #expect(ChambersBackdropStyle.fromStored("Twilight Dusk") == .darkArchivalPaper)
        #expect(ChambersBackdropStyle.fromStored("Cobalt Skyline") == .cobaltSkyline)

        let rawSocratic = """
        {
          "questions": [
            {
              "focus_area": "Zone of Danger",
              "prompt": "Why did Cardozo distinguish Helen Palsgraf's foreseeability from the guard pulling the man with the package?",
              "anchor_page": 3,
              "hint": "Look at whether negligence toward the package holder transfers to an unforeseeable plaintiff."
            }
          ]
        }
        """
        let organic = CharlesProMobileStore.parseOrganicSocraticQuestions(from: rawSocratic)
        #expect(organic.count == 1)
        #expect(organic.first?.focusArea == "Zone of Danger")
        #expect(organic.first?.anchorPage == 3)
    }
}
