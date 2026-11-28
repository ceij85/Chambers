import CharlesProShared
import CryptoKit
import Foundation
import Testing

@Suite("Chambers Build 4 — Sterling Bridge & Guided Opinion PDFs")
@MainActor
struct SterlingBridgeTests {

    private func makeSamplePDF(in dir: URL, filename: String, bodyText: String) throws -> URL {
        let escaped = bodyText
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "(", with: "\\(")
            .replacingOccurrences(of: ")", with: "\\)")
        let stream = "BT /F1 12 Tf 72 720 Td (\(escaped)) Tj ET"
        let minimalPDF = """
        %PDF-1.4
        1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
        2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
        3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj
        4 0 obj << /Length \(stream.utf8.count) >> stream
        \(stream)
        endstream endobj
        5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj
        xref
        0 6
        0000000000 65535 f 
        0000000009 00000 n 
        0000000058 00000 n 
        0000000115 00000 n 
        0000000241 00000 n 
        0000000390 00000 n 
        trailer << /Size 6 /Root 1 0 R >>
        startxref
        460
        %%EOF
        """
        let url = dir.appendingPathComponent(filename)
        try Data(minimalPDF.utf8).write(to: url)
        return url
    }

    @Test("New Opinion PDF imports any distinct opinion without SHA-256 mismatch errors and keeps PDF bytes read-only")
    func newOpinionPDFImportsMultipleDistinctOpinions() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersBuild4Tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pdfA = try makeSamplePDF(in: tempDir, filename: "Brown_v_Board.pdf", bodyText: "Separate educational facilities are inherently unequal.")
        let pdfB = try makeSamplePDF(in: tempDir, filename: "Palsgraf_v_LIRR.pdf", bodyText: "The risk reasonably to be perceived defines the duty.")

        let store = CharlesProMobileStore(
            sessionsDirectory: tempDir,
            initialWorkspacePolicy: .studyOnly
        )

        let briefA = store.importNewOpinionPDF(from: pdfA)
        let briefB = store.importNewOpinionPDF(from: pdfB)

        #expect(briefA != nil)
        #expect(briefB != nil)
        #expect(store.guidedBriefs.count == 2)
        #expect(briefA?.document.sourceSha256 != briefB?.document.sourceSha256)
        #expect(briefB?.document.title == "Palsgraf v LIRR")
        #expect(store.selectedGuidedBriefId == briefB?.id)
        #expect(store.errorMessage == nil)

        // Verify stored PDF bytes remain untouched
        if let b = briefB {
            let originalBytes = try Data(contentsOf: pdfB)
            let storedBytes = try Data(contentsOf: store.pdfURL(for: b))
            #expect(storedBytes == originalBytes)
        }
    }

    @Test("SterlingChunkVerifier verifies verbatim quotes and flags dissents, footnotes, page mismatches, and unverified spans")
    func verifiesChunksAndFlagsHumanReview() {
        let chunks = PDFChunkExtractor.extractChunks(fromPages: [
            (0, "The risk reasonably to be perceived defines the duty to be obeyed, and risk imports relation.\n\nfn. 1 See lower court record at 14."),
            (1, "Andrews, J., dissenting. Every one owes to the world at large the duty of refraining from those acts that may unreasonably threaten the safety of others.")
        ])

        #expect(chunks.count >= 2)
        #expect(chunks.contains(where: { $0.sectionHint == .dissent }))

        let rawSterlingJSON = """
        ```json
        {
          "overview": "Cardozo defines duty relationally; Andrews dissents with a broader proximate-cause approach.",
          "steps": {
            "rule": "Negligence is relational; foreseeability defines duty.",
            "dissent": "Andrews argues duty runs to the world at large."
          },
          "cited_chunks": [
            {
              "step": "rule",
              "chunk_id": "P1-C1",
              "page": 1,
              "speaker": "Majority",
              "quote": "The risk reasonably to be perceived defines the duty to be obeyed",
              "supporting_point": "Core relational duty rule"
            },
            {
              "step": "dissent",
              "chunk_id": "P2-C1",
              "page": 2,
              "speaker": "Dissent",
              "quote": "Every one owes to the world at large the duty of refraining",
              "supporting_point": "Andrews dissenting duty standard"
            },
            {
              "step": "facts",
              "chunk_id": "P1-C1",
              "page": 2,
              "speaker": "Majority",
              "quote": "risk imports relation",
              "supporting_point": "Page mismatch test (actually on p. 1)"
            },
            {
              "step": "holding",
              "chunk_id": "P1-C1",
              "page": 1,
              "speaker": "Majority",
              "quote": "This invented sentence does not appear in the opinion at all",
              "supporting_point": "Unverified quote test"
            }
          ]
        }
        ```
        """

        let result = SterlingChunkVerifier.verify(
            rawResponse: rawSterlingJSON,
            chunks: chunks,
            engineLabel: "Sterling (MacBook Pro 30B)"
        )

        #expect(result.citedChunks.count == 4)
        #expect(result.verifiedChunkCount == 2) // majority rule + verbatim dissent

        let majorityChunk = result.citedChunks[0]
        #expect(majorityChunk.verificationStatus == .verified)
        #expect(majorityChunk.needsHumanReview == false)
        #expect(majorityChunk.jumpPageNumber == 1)

        let dissentChunk = result.citedChunks[1]
        #expect(dissentChunk.verificationStatus == .verified)
        #expect(dissentChunk.needsHumanReview == true)
        #expect(dissentChunk.humanReviewReason?.contains("Dissent") == true)

        let mismatchChunk = result.citedChunks[2]
        #expect(mismatchChunk.verificationStatus == .pageMismatch)
        #expect(mismatchChunk.verifiedPage == 1)
        #expect(mismatchChunk.jumpPageNumber == 1)
        #expect(mismatchChunk.needsHumanReview == true)

        let unverifiedChunk = result.citedChunks[3]
        #expect(unverifiedChunk.verificationStatus == .unverified)
        #expect(unverifiedChunk.needsHumanReview == true)
        #expect(result.flaggedChunkCount == 3)
        #expect(!result.humanReviewFlags.isEmpty)
    }

    @Test("Sterling Bridge enforces STRICT_NO_AI with zero HTTP requests")
    func sterlingBridgeBlockedUnderStrictNoAI() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersStrictNoAI-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pdfURL = try makeSamplePDF(in: tempDir, filename: "ExamCase.pdf", bodyText: "The risk reasonably to be perceived defines the duty.")

        var networkCalls = 0
        let loader: CharlesProMobileStore.RequestLoader = { req in
            networkCalls += 1
            return (Data(), HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(primaryURL: "https://primary.local"),
            initialWorkspacePolicy: .strictNoAI
        )

        let brief = try #require(store.importNewOpinionPDF(from: pdfURL))
        await store.runSterlingBreakdown(for: brief.id)

        #expect(networkCalls == 0)
        #expect(store.sterlingBreakdownError?.contains("STRICT_NO_AI") == true)
        #expect(store.selectedGuidedBrief?.sterlingBreakdown == nil)
    }

    @Test("Sterling Bridge executes end-to-end breakdown over Tailscale host and persists verified chunks")
    func sterlingBridgeEndToEndBreakdown() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersBridgeE2E-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let pdfURL = try makeSamplePDF(in: tempDir, filename: "Palsgraf.pdf", bodyText: "The risk reasonably to be perceived defines the duty.")

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path.hasSuffix("/v1/models") {
                let body = #"{"data":[{"id":"Qwen3-30B-A3B-MLX-4bit"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let innerJSON = #"{"overview":"Duty is relational.","steps":{"rule":"Risk defines duty."},"cited_chunks":[{"step":"rule","chunk_id":"P1-C1","page":1,"speaker":"Majority","quote":"The risk reasonably to be perceived defines the duty.","supporting_point":"Core holding"}]}"#
            let responsePayload: [String: Any] = [
                "choices": [["message": ["content": innerJSON]]]
            ]
            let data = try JSONSerialization.data(withJSONObject: responsePayload)
            return (data, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(primaryURL: "https://primary.local"),
            initialWorkspacePolicy: .studyOnly
        )

        let brief = try #require(store.importNewOpinionPDF(from: pdfURL))
        await store.runSterlingBreakdown(for: brief.id)

        let updated = try #require(store.selectedGuidedBrief)
        let breakdown = try #require(updated.sterlingBreakdown)
        #expect(breakdown.verifiedChunkCount == 1)
        #expect(breakdown.citedChunks.first?.jumpPageNumber == 1)
        #expect(store.sterlingBreakdownError == nil)

        // Confirm sidecar JSON persistence
        let reloaded = try store.guidedBriefStore.loadAllBriefs()
        #expect(reloaded.first?.sterlingBreakdown?.verifiedChunkCount == 1)
    }
}
