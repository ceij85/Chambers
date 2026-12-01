import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

// MARK: - Sterling Bridge: On-the-Fly Page-Indexed PDF Chunking, Verbatim Verification & Human-Review Flags
// Architectural Invariants:
// 1. Strictly read-only on the source PDF (never mutates PDF bytes on disk).
// 2. Strictly gated by CoursePolicyGate (`STRICT_NO_AI` -> zero HTTP requests).
// 3. Deterministically verifies every cited quote against extracted page-indexed chunks
//    and flags dissents, concurrences, footnotes, page mismatches, and unverified spans
//    for explicit human review.

public enum PDFChunkSectionHint: String, Codable, Equatable, Sendable {
    case majority = "Majority"
    case dissent = "Dissent"
    case concurrence = "Concurrence"
    case footnote = "Footnote"
    case header = "Header / Caption"

    public var warrantsHumanReview: Bool {
        switch self {
        case .dissent, .concurrence, .footnote:
            return true
        case .majority, .header:
            return false
        }
    }
}

public struct PDFPageChunk: Codable, Equatable, Identifiable, Sendable {
    public var id: String { chunkId }
    public let chunkId: String
    /// One-based PDF page number for display and citations.
    public let pageNumber: Int
    /// Zero-based PDF page index for `PDFDocument.page(at:)`.
    public let pageIndex: Int
    public let sectionHint: PDFChunkSectionHint
    public let text: String

    public init(
        chunkId: String,
        pageNumber: Int,
        pageIndex: Int,
        sectionHint: PDFChunkSectionHint,
        text: String
    ) {
        self.chunkId = chunkId
        self.pageNumber = max(1, pageNumber)
        self.pageIndex = max(0, pageIndex)
        self.sectionHint = sectionHint
        self.text = text
    }
}

public enum SterlingChunkVerificationStatus: String, Codable, Equatable, Sendable {
    case verified = "VERIFIED"
    case pageMismatch = "PAGE_MISMATCH"
    case unverified = "UNVERIFIED"

    public var label: String {
        switch self {
        case .verified: return "Verified Verbatim"
        case .pageMismatch: return "Found on Different Page"
        case .unverified: return "Needs Direct Check"
        }
    }
}

public struct SterlingCitedChunk: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let step: GuidedBriefStep
    public let chunkId: String?
    public let quote: String
    /// One-based page number Sterling claimed.
    public let claimedPage: Int
    /// One-based page number where deterministic verification actually located the quote (if found).
    public let verifiedPage: Int?
    public let speakerRole: SourceSpeakerRole
    public let supportingPoint: String
    public let verificationStatus: SterlingChunkVerificationStatus
    public let needsHumanReview: Bool
    public let humanReviewReason: String?

    public init(
        id: UUID = UUID(),
        step: GuidedBriefStep,
        chunkId: String? = nil,
        quote: String,
        claimedPage: Int,
        verifiedPage: Int? = nil,
        speakerRole: SourceSpeakerRole = .majority,
        supportingPoint: String = "",
        verificationStatus: SterlingChunkVerificationStatus,
        needsHumanReview: Bool,
        humanReviewReason: String? = nil
    ) {
        self.id = id
        self.step = step
        self.chunkId = chunkId
        self.quote = quote
        self.claimedPage = max(1, claimedPage)
        self.verifiedPage = verifiedPage.map { max(1, $0) }
        self.speakerRole = speakerRole
        self.supportingPoint = supportingPoint
        self.verificationStatus = verificationStatus
        self.needsHumanReview = needsHumanReview
        self.humanReviewReason = humanReviewReason
    }

    /// Best one-based page number for 1-tap PDF jump.
    public var jumpPageNumber: Int {
        verifiedPage ?? claimedPage
    }

    /// Zero-based page index for `PDFPageJumpRequest`.
    public var jumpPageIndex: Int {
        max(0, jumpPageNumber - 1)
    }
}

public struct SterlingReviewFlag: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let area: String
    public let pageNumber: Int?
    public let reason: String
    public let excerpt: String

    public init(
        id: UUID = UUID(),
        area: String,
        pageNumber: Int? = nil,
        reason: String,
        excerpt: String = ""
    ) {
        self.id = id
        self.area = area
        self.pageNumber = pageNumber
        self.reason = reason
        self.excerpt = excerpt
    }
}

public struct SterlingBreakdownResult: Codable, Equatable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let engineLabel: String
    public let overview: String
    public let speakingPoints: [String]?
    public let counterarguments: [String]?
    public let steps: [GuidedBriefStep: String]
    public let citedChunks: [SterlingCitedChunk]
    public let humanReviewFlags: [SterlingReviewFlag]
    public let totalChunksIndexed: Int

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        engineLabel: String,
        overview: String,
        speakingPoints: [String]? = nil,
        counterarguments: [String]? = nil,
        steps: [GuidedBriefStep: String],
        citedChunks: [SterlingCitedChunk],
        humanReviewFlags: [SterlingReviewFlag],
        totalChunksIndexed: Int
    ) {
        self.id = id
        self.createdAt = createdAt
        self.engineLabel = engineLabel
        self.overview = overview
        self.speakingPoints = speakingPoints
        self.counterarguments = counterarguments
        self.steps = steps
        self.citedChunks = citedChunks
        self.humanReviewFlags = humanReviewFlags
        self.totalChunksIndexed = totalChunksIndexed
    }

    public var verifiedChunkCount: Int {
        citedChunks.filter { $0.verificationStatus == .verified }.count
    }

    public var flaggedChunkCount: Int {
        citedChunks.filter { $0.needsHumanReview }.count
    }
}

// MARK: - Deterministic Read-Only PDF Chunk Extractor

public enum PDFChunkExtractor {
    /// Extracts clean, page-indexed chunks from a read-only PDF file.
    public static func extractChunks(
        from pdfURL: URL,
        maxCharactersPerChunk: Int = 900,
        maxTotalChunks: Int = 40
    ) -> [PDFPageChunk] {
        #if canImport(PDFKit)
        guard let doc = PDFDocument(url: pdfURL), doc.pageCount > 0 else { return [] }
        var pages: [(pageIndex: Int, text: String)] = []
        for idx in 0..<doc.pageCount {
            let text = doc.page(at: idx)?.string ?? ""
            pages.append((idx, text))
        }
        return extractChunks(
            fromPages: pages,
            maxCharactersPerChunk: maxCharactersPerChunk,
            maxTotalChunks: maxTotalChunks
        )
        #else
        return []
        #endif
    }

    /// Extracts a section-balanced subset of chunks (opening pages, evenly sampled majority reasoning,
    /// and any detected dissent/concurrence passages) so smaller local/remote models stay fast and within context.
    public static func extractBalancedChunks(
        from pdfURL: URL,
        maxCharactersPerChunk: Int = 850,
        maxTotalChunks: Int = 16
    ) -> [PDFPageChunk] {
        let all = extractChunks(from: pdfURL, maxCharactersPerChunk: maxCharactersPerChunk, maxTotalChunks: 80)
        return balanceChunks(all, maxTotalChunks: maxTotalChunks)
    }

    public static func balanceChunks(_ all: [PDFPageChunk], maxTotalChunks: Int = 16) -> [PDFPageChunk] {
        guard all.count > maxTotalChunks, maxTotalChunks > 0 else { return all }
        var selectedIndices = Set<Int>()
        // 1. Always keep opening chunks (caption, facts, posture)
        for i in 0..<min(4, all.count) {
            selectedIndices.insert(i)
        }
        // 2. Reserve slots for dissents / concurrences so opposing views aren't truncated
        let specialIndices = all.indices.filter {
            all[$0].sectionHint == .dissent || all[$0].sectionHint == .concurrence
        }
        for idx in specialIndices.prefix(4) {
            selectedIndices.insert(idx)
        }
        // 3. Evenly sample remaining slots across the rest of the opinion
        let remainingBudget = max(0, maxTotalChunks - selectedIndices.count)
        if remainingBudget > 0 {
            let candidates = all.indices.filter { !selectedIndices.contains($0) }
            if candidates.count <= remainingBudget {
                candidates.forEach { selectedIndices.insert($0) }
            } else {
                for step in 0..<remainingBudget {
                    let pos = (step * candidates.count) / remainingBudget
                    selectedIndices.insert(candidates[pos])
                }
            }
        }
        return selectedIndices.sorted().map { all[$0] }
    }

    /// Pure-Swift page-text chunker (testable without UIKit/PDFKit).
    public static func extractChunks(
        fromPages pages: [(pageIndex: Int, text: String)],
        maxCharactersPerChunk: Int = 900,
        maxTotalChunks: Int = 40
    ) -> [PDFPageChunk] {
        var result: [PDFPageChunk] = []
        var activeOpinionSection: PDFChunkSectionHint = .majority

        for (pageIndex, rawPageText) in pages {
            let pageNumber = pageIndex + 1
            let cleanedPage = rawPageText
                .replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanedPage.isEmpty else { continue }

            let paragraphs = cleanedPage
                .components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            var buffer = ""
            var chunkNumOnPage = 1

            func flushBuffer() {
                let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return }
                let detected = detectSectionHint(for: text, inherited: activeOpinionSection, isFirstPageChunk: pageIndex == 0 && chunkNumOnPage == 1)
                if detected == .dissent || detected == .concurrence {
                    activeOpinionSection = detected
                }
                let chunkId = "P\(pageNumber)-C\(chunkNumOnPage)"
                result.append(
                    PDFPageChunk(
                        chunkId: chunkId,
                        pageNumber: pageNumber,
                        pageIndex: pageIndex,
                        sectionHint: detected,
                        text: text
                    )
                )
                chunkNumOnPage += 1
                buffer = ""
            }

            for para in paragraphs {
                let paraHint = detectSectionHint(
                    for: para,
                    inherited: activeOpinionSection,
                    isFirstPageChunk: pageIndex == 0 && chunkNumOnPage == 1 && buffer.isEmpty
                )
                let bufferHint = buffer.isEmpty
                    ? paraHint
                    : detectSectionHint(
                        for: buffer,
                        inherited: activeOpinionSection,
                        isFirstPageChunk: pageIndex == 0 && chunkNumOnPage == 1
                    )
                if !buffer.isEmpty && (paraHint != bufferHint || (buffer.count + para.count + 2) > maxCharactersPerChunk) {
                    flushBuffer()
                    if result.count >= maxTotalChunks { return result }
                }
                if para.count > maxCharactersPerChunk {
                    // Split oversized single paragraph along sentence/space boundaries
                    var remaining = para[...]
                    while !remaining.isEmpty {
                        if result.count >= maxTotalChunks { return result }
                        if remaining.count <= maxCharactersPerChunk {
                            buffer = buffer.isEmpty ? String(remaining) : "\(buffer)\n\n\(remaining)"
                            break
                        }
                        let cutIdx = remaining.index(remaining.startIndex, offsetBy: maxCharactersPerChunk)
                        let slice = remaining[..<cutIdx]
                        let splitAt = slice.lastIndex(of: " ") ?? cutIdx
                        buffer = String(remaining[..<splitAt])
                        flushBuffer()
                        remaining = remaining[splitAt...].drop(while: { $0.isWhitespace })
                    }
                } else {
                    buffer = buffer.isEmpty ? para : "\(buffer)\n\n\(para)"
                }
            }
            flushBuffer()
            if result.count >= maxTotalChunks { return result }
        }

        return result
    }

    public static func detectSectionHint(
        for text: String,
        inherited: PDFChunkSectionHint,
        isFirstPageChunk: Bool
    ) -> PDFChunkSectionHint {
        let lowered = text.lowercased()
        if lowered.contains("dissenting") || lowered.contains("i dissent") || lowered.contains("dissenting opinion") {
            return .dissent
        }
        if lowered.contains("concurring") || lowered.contains("i concur") || lowered.contains("concurring opinion") {
            return .concurrence
        }
        if lowered.contains("footnote")
            || lowered.range(of: #"(?m)^\s*(fn\.|n\.\s*\d+|\*\s*\d+|\[\d+\])"#, options: .regularExpression) != nil {
            return .footnote
        }
        if isFirstPageChunk && (lowered.contains("syllabus") || lowered.contains("supreme court") || lowered.contains(" v. ")) && text.count < 320 {
            return .header
        }
        return inherited
    }

    /// Normalizes whitespace, curly quotes, and hyphens for deterministic verbatim substring verification.
    public static func normalizeForMatching(_ text: String) -> String {
        let replaced = text
            .replacingOccurrences(of: "\u{2018}", with: "'")
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{2014}", with: "-")
            .replacingOccurrences(of: "\u{2013}", with: "-")
            .replacingOccurrences(of: "\u{00AD}", with: "")
            .lowercased()
        return replaced
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

// MARK: - Deterministic Verbatim Chunk Verifier & Human-Review Flagger

public enum SterlingChunkVerifier {
    public static func buildPrompt(
        caseTitle: String,
        chunks: [PDFPageChunk]
    ) -> (system: String, user: String) {
        let system = """
        You are Earl Grey, a warm, articulate, British-voiced legal tutor inside Chambers helping pre-law and first-year law students understand judicial opinions deeply and speak knowledgeably in class.
        Break down the supplied judicial opinion strictly from the provided page-indexed PDF chunks.
        Never invent outside holdings, citations, or facts not present in the chunks.
        Every cited quote MUST be copied verbatim from one of the supplied chunks, with its exact chunk_id and 1-based page number.
        Return ONLY valid JSON matching this schema:
        {
          "overview": "2-3 clear, plain-English sentences explaining what happened, what the court decided, and why it matters",
          "speaking_points": [
            "3-4 concise oral talking points so a student can explain the case clearly and confidently in seminar or cold-call discussion"
          ],
          "counterarguments": [
            "1-2 key counterarguments, limiting principles, or dissenting tensions to anticipate if pressed by a professor"
          ],
          "steps": {
            "proceduralPosture": "...",
            "facts": "...",
            "issue": "...",
            "rule": "...",
            "application": "...",
            "conclusion": "...",
            "holding": "...",
            "dissent": "..."
          },
          "cited_chunks": [
            {
              "step": "rule",
              "chunk_id": "P1-C2",
              "page": 1,
              "speaker": "Majority",
              "quote": "exact verbatim text from the chunk",
              "supporting_point": "why this passage matters"
            }
          ],
          "review_notes": [
            {
              "area": "Dissent / Footnote / Ambiguity",
              "page": 2,
              "reason": "why a human reader should verify this span directly"
            }
          ]
        }
        """

        let chunkListing = chunks.map { chunk in
            "[\(chunk.chunkId) | Page \(chunk.pageNumber) | \(chunk.sectionHint.rawValue)]\n\(chunk.text)"
        }.joined(separator: "\n\n---\n\n")

        let user = """
        OPINION TITLE: \(caseTitle)
        TOTAL INDEXED CHUNKS: \(chunks.count)

        PAGE-INDEXED PDF CHUNKS:
        \(chunkListing)
        """

        return (system, user)
    }

    /// Parses Sterling's raw JSON response, deterministically verifies every cited quote against
    /// the extracted `PDFPageChunk`s, and builds explicit human-review flags.
    public static func verify(
        rawResponse: String,
        chunks: [PDFPageChunk],
        engineLabel: String,
        hasSelectableTextLayer: Bool = true
    ) -> SterlingBreakdownResult {
        let cleaned = stripReasoningAndFences(rawResponse)
        var overview = ""
        var speakingPoints: [String] = []
        var counterarguments: [String] = []
        var steps: [GuidedBriefStep: String] = [:]
        var verifiedCitations: [SterlingCitedChunk] = []
        var reviewFlags: [SterlingReviewFlag] = []

        if !hasSelectableTextLayer {
            reviewFlags.append(
                SterlingReviewFlag(
                    area: "Scanned PDF",
                    pageNumber: 1,
                    reason: "This PDF has no selectable text layer. Verify all passages directly against the scanned pages."
                )
            )
        }

        let normalizedChunks: [(chunk: PDFPageChunk, normalized: String)] = chunks.map {
            ($0, PDFChunkExtractor.normalizeForMatching($0.text))
        }

        if let jsonObj = extractJSONObject(from: cleaned) {
            overview = (jsonObj["overview"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let rawPoints = jsonObj["speaking_points"] as? [String] {
                speakingPoints = rawPoints
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
            if let rawCounters = jsonObj["counterarguments"] as? [String] {
                counterarguments = rawCounters
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }

            if let rawSteps = jsonObj["steps"] as? [String: Any] {
                for step in GuidedBriefStep.allCases {
                    if let text = rawSteps[step.rawValue] as? String {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            steps[step] = trimmed
                        }
                    }
                }
            }

            if let rawCitations = jsonObj["cited_chunks"] as? [[String: Any]] {
                for item in rawCitations {
                    guard let rawQuote = item["quote"] as? String else { continue }
                    let quote = rawQuote.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !quote.isEmpty else { continue }

                    let stepRaw = (item["step"] as? String) ?? "rule"
                    let step = GuidedBriefStep(rawValue: stepRaw) ?? .rule
                    let claimedPage = max(1, (item["page"] as? Int) ?? 1)
                    let claimedChunkId = (item["chunk_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    let speaker = parseSpeakerRole(item["speaker"] as? String)
                    let supportingPoint = ((item["supporting_point"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                    let normQuote = PDFChunkExtractor.normalizeForMatching(quote)
                    let samePageMatch = normalizedChunks.first {
                        $0.chunk.pageNumber == claimedPage && $0.normalized.contains(normQuote)
                    }
                    let anyPageMatch = samePageMatch ?? normalizedChunks.first {
                        $0.normalized.contains(normQuote)
                    }

                    let status: SterlingChunkVerificationStatus
                    let verifiedPage: Int?
                    var needsReview = false
                    var reviewReasons: [String] = []

                    if let match = samePageMatch {
                        status = .verified
                        verifiedPage = match.chunk.pageNumber
                        if match.chunk.sectionHint.warrantsHumanReview {
                            needsReview = true
                            reviewReasons.append("\(match.chunk.sectionHint.rawValue) span — confirm binding weight directly in the opinion.")
                        }
                    } else if let match = anyPageMatch {
                        status = .pageMismatch
                        verifiedPage = match.chunk.pageNumber
                        needsReview = true
                        reviewReasons.append("Earl Grey cited p. \(claimedPage), but verbatim text appears on p. \(match.chunk.pageNumber).")
                        if match.chunk.sectionHint.warrantsHumanReview {
                            reviewReasons.append("\(match.chunk.sectionHint.rawValue) span — confirm binding weight.")
                        }
                    } else {
                        status = .unverified
                        verifiedPage = nil
                        needsReview = true
                        reviewReasons.append("Quote did not match verbatim in the PDF text — verify directly on p. \(claimedPage).")
                    }

                    if speaker == .dissent || speaker == .concurrence || speaker == .footnote || speaker == .reporterHeadnote {
                        needsReview = true
                        let note = "\(speaker.rawValue) passage — verify whether persuasive or non-binding."
                        if !reviewReasons.contains(where: { $0.contains(speaker.rawValue) }) {
                            reviewReasons.append(note)
                        }
                    }

                    let combinedReason = reviewReasons.isEmpty ? nil : reviewReasons.joined(separator: " ")
                    let cited = SterlingCitedChunk(
                        step: step,
                        chunkId: anyPageMatch?.chunk.chunkId ?? claimedChunkId,
                        quote: quote,
                        claimedPage: claimedPage,
                        verifiedPage: verifiedPage,
                        speakerRole: speaker,
                        supportingPoint: supportingPoint,
                        verificationStatus: status,
                        needsHumanReview: needsReview,
                        humanReviewReason: combinedReason
                    )
                    verifiedCitations.append(cited)

                    if needsReview, let reason = combinedReason {
                        reviewFlags.append(
                            SterlingReviewFlag(
                                area: "\(step.title) · \(speaker.rawValue)",
                                pageNumber: cited.jumpPageNumber,
                                reason: reason,
                                excerpt: quote
                            )
                        )
                    }
                }
            }

            if let rawNotes = jsonObj["review_notes"] as? [[String: Any]] {
                for note in rawNotes {
                    let area = ((note["area"] as? String) ?? "Human Review").trimmingCharacters(in: .whitespacesAndNewlines)
                    let reason = ((note["reason"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let page = note["page"] as? Int
                    if !reason.isEmpty {
                        reviewFlags.append(
                            SterlingReviewFlag(area: area, pageNumber: page, reason: reason)
                        )
                    }
                }
            }
        } else {
            // Non-JSON fallback: preserve raw overview and flag for full human review
            overview = cleaned
            reviewFlags.append(
                SterlingReviewFlag(
                    area: "Unstructured Response",
                    pageNumber: 1,
                    reason: "Earl Grey returned prose instead of structured chunk JSON. Review directly against the opinion PDF."
                )
            )
        }

        // Also surface any dissent/footnote chunks detected in the PDF that Sterling didn't cite
        let citedChunkIds = Set(verifiedCitations.compactMap(\.chunkId))
        for chunk in chunks where chunk.sectionHint.warrantsHumanReview && !citedChunkIds.contains(chunk.chunkId) {
            let preview = String(chunk.text.prefix(140)).trimmingCharacters(in: .whitespacesAndNewlines)
            reviewFlags.append(
                SterlingReviewFlag(
                    area: "\(chunk.sectionHint.rawValue) Detected (\(chunk.chunkId))",
                    pageNumber: chunk.pageNumber,
                    reason: "Uncited \(chunk.sectionHint.rawValue.lowercased()) passage detected on p. \(chunk.pageNumber) — review directly.",
                    excerpt: preview
                )
            )
            if reviewFlags.count >= 12 { break }
        }

        return SterlingBreakdownResult(
            engineLabel: engineLabel,
            overview: overview,
            speakingPoints: speakingPoints.isEmpty ? nil : speakingPoints,
            counterarguments: counterarguments.isEmpty ? nil : counterarguments,
            steps: steps,
            citedChunks: verifiedCitations,
            humanReviewFlags: reviewFlags,
            totalChunksIndexed: chunks.count
        )
    }

    private static func stripReasoningAndFences(_ raw: String) -> String {
        var text = raw.replacingOccurrences(
            of: #"<think>[\s\S]*?</think>"#,
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "```json", with: "")
        text = text.replacingOccurrences(of: "```", with: "")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJSONObject(from text: String) -> [String: Any]? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return obj
    }

    private static func parseSpeakerRole(_ raw: String?) -> SourceSpeakerRole {
        guard let raw else { return .majority }
        let lowered = raw.lowercased()
        if lowered.contains("dissent") { return .dissent }
        if lowered.contains("concur") { return .concurrence }
        if lowered.contains("footnote") { return .footnote }
        if lowered.contains("headnote") || lowered.contains("reporter") { return .reporterHeadnote }
        if lowered.contains("quoted") || lowered.contains("authority") { return .quotedAuthority }
        return .majority
    }
}
