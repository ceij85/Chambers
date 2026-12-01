import Foundation

// MARK: - Zero-Key Public Reporter Client (Harvard CAP static.case.law + Library of Congress U.S. Reports)
// 100% free, zero-subscription, zero-API-key, public-domain case law access for open-source distribution.

public enum PublicReporterSource: String, Codable, Equatable, Sendable {
    case harvardCAP = "Harvard Caselaw Access Project"
    case libraryOfCongress = "Library of Congress (U.S. Reports)"
    case webCapture = "Public Web Reader"
}

public struct PublicOpinionSection: Codable, Equatable, Sendable {
    public let roleLabel: String
    public let author: String
    public let text: String

    public init(roleLabel: String, author: String = "", text: String) {
        self.roleLabel = roleLabel
        self.author = author
        self.text = text
    }
}

public struct PublicOpinionDocument: Codable, Equatable, Sendable {
    public let caseName: String
    public let citation: String
    public let court: String
    public let decisionDate: String
    public let sourceURL: String
    public let judges: String
    public let sections: [PublicOpinionSection]
    public let attributionNotice: String

    public init(
        caseName: String,
        citation: String,
        court: String,
        decisionDate: String,
        sourceURL: String,
        judges: String = "",
        sections: [PublicOpinionSection],
        attributionNotice: String
    ) {
        self.caseName = caseName
        self.citation = citation
        self.court = court
        self.decisionDate = decisionDate
        self.sourceURL = sourceURL
        self.judges = judges
        self.sections = sections
        self.attributionNotice = attributionNotice
    }
}

public struct PublicCaseSearchResult: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let caseName: String
    public let citation: String
    public let court: String
    public let dateFiled: String
    public let summary: String
    public let sourceURL: String
    public let pdfURL: String?
    public let caseJSONURL: String?
    public let source: PublicReporterSource

    public init(
        id: String,
        caseName: String,
        citation: String,
        court: String,
        dateFiled: String,
        summary: String = "",
        sourceURL: String,
        pdfURL: String? = nil,
        caseJSONURL: String? = nil,
        source: PublicReporterSource
    ) {
        self.id = id
        self.caseName = caseName
        self.citation = citation
        self.court = court
        self.dateFiled = dateFiled
        self.summary = summary
        self.sourceURL = sourceURL
        self.pdfURL = pdfURL
        self.caseJSONURL = caseJSONURL
        self.source = source
    }
}

public struct ParsedCitation: Equatable, Sendable {
    public let volume: String
    public let reporterSlug: String
    public let reporterDisplay: String
    public let page: String
}

public enum PublicReporterClient {
    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let reporterSlugMap: [String: (slug: String, display: String)] = [
        "u.s.": ("us", "U.S."),
        "us": ("us", "U.S."),
        "s.ct.": ("s-ct", "S. Ct."),
        "s. ct.": ("s-ct", "S. Ct."),
        "sct": ("s-ct", "S. Ct."),
        "f.": ("f", "F."),
        "f": ("f", "F."),
        "f.2d": ("f2d", "F.2d"),
        "f2d": ("f2d", "F.2d"),
        "f.3d": ("f3d", "F.3d"),
        "f3d": ("f3d", "F.3d"),
        "f.supp.": ("f-supp", "F. Supp."),
        "f. supp.": ("f-supp", "F. Supp."),
        "f.supp.2d": ("f-supp-2d", "F. Supp. 2d"),
        "f. supp. 2d": ("f-supp-2d", "F. Supp. 2d"),
        "f.supp.3d": ("f-supp-3d", "F. Supp. 3d"),
        "f. supp. 3d": ("f-supp-3d", "F. Supp. 3d"),
        "n.y.": ("ny", "N.Y."),
        "ny": ("ny", "N.Y."),
        "n.y.2d": ("ny2d", "N.Y.2d"),
        "n.y.3d": ("ny3d", "N.Y.3d"),
        "n.e.": ("ne", "N.E."),
        "ne": ("ne", "N.E."),
        "n.e.2d": ("ne2d", "N.E.2d"),
        "ne2d": ("ne2d", "N.E.2d"),
        "n.e.3d": ("ne3d", "N.E.3d"),
        "n.w.": ("nw", "N.W."),
        "n.w.2d": ("nw2d", "N.W.2d"),
        "a.2d": ("a2d", "A.2d"),
        "a.3d": ("a3d", "A.3d"),
        "p.": ("p", "P."),
        "p.2d": ("p2d", "P.2d"),
        "p.3d": ("p3d", "P.3d"),
        "so.": ("so", "So."),
        "so.2d": ("so2d", "So. 2d"),
        "so. 2d": ("so2d", "So. 2d"),
        "so.3d": ("so3d", "So. 3d"),
        "so. 3d": ("so3d", "So. 3d"),
        "s.e.2d": ("se2d", "S.E.2d"),
        "s.w.2d": ("sw2d", "S.W.2d"),
        "s.w.3d": ("sw3d", "S.W.3d"),
        "cal.": ("cal", "Cal."),
        "cal.2d": ("cal-2d", "Cal. 2d"),
        "cal. 2d": ("cal-2d", "Cal. 2d"),
        "cal.3d": ("cal-3d", "Cal. 3d"),
        "cal. 3d": ("cal-3d", "Cal. 3d"),
        "cal.4th": ("cal-4th", "Cal. 4th"),
        "cal. 4th": ("cal-4th", "Cal. 4th"),
        "cal.5th": ("cal-5th", "Cal. 5th"),
        "cal. 5th": ("cal-5th", "Cal. 5th"),
        "ill.": ("ill", "Ill."),
        "ill.2d": ("ill-2d", "Ill. 2d"),
        "ill. 2d": ("ill-2d", "Ill. 2d"),
        "tex.": ("tex", "Tex."),
    ]

    /// Parses citations such as "248 N.Y. 339", "347 U.S. 483", "162 N.E. 99", "99 F.3d 123".
    public static func parseCitation(_ raw: String) -> ParsedCitation? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let pattern = #"^(\d+)\s+([A-Za-z0-9.\s]+?)\s+(\d+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)),
              let volRange = Range(match.range(at: 1), in: cleaned),
              let repRange = Range(match.range(at: 2), in: cleaned),
              let pageRange = Range(match.range(at: 3), in: cleaned) else {
            return nil
        }

        let volume = String(cleaned[volRange])
        let rawReporter = String(cleaned[repRange])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let page = String(cleaned[pageRange])

        let collapsed = rawReporter.replacingOccurrences(of: " ", with: "")
        guard let entry = reporterSlugMap[rawReporter] ?? reporterSlugMap[collapsed] else {
            return nil
        }
        return ParsedCitation(volume: volume, reporterSlug: entry.slug, reporterDisplay: entry.display, page: page)
    }

    public static func searchPublicCases(
        query: String,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> [PublicCaseSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw NSError(domain: "PublicReporter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Enter a citation (e.g. 248 N.Y. 339) or U.S. Supreme Court case name."])
        }

        var collected: [PublicCaseSearchResult] = []

        if let parsed = parseCitation(trimmed) {
            if let capResults = try? await lookupHarvardCAPCitation(parsed, requestLoader: requestLoader) {
                collected.append(contentsOf: capResults)
            }
        }

        if let locResults = try? await searchLibraryOfCongressUSReports(query: trimmed, requestLoader: requestLoader) {
            collected.append(contentsOf: locResults)
        }

        if collected.isEmpty && parseCitation(trimmed) != nil {
            throw NSError(
                domain: "PublicReporter",
                code: 404,
                userInfo: [NSLocalizedDescriptionKey: "No matching opinion found for \(trimmed) in the public archive. Try searching in the Public Legal Browser tab."]
            )
        }

        return collected
    }

    public static func lookupHarvardCAPCitation(
        _ citation: ParsedCitation,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> [PublicCaseSearchResult] {
        let paddedPage = citation.page.count < 4
            ? String(repeating: "0", count: 4 - citation.page.count) + citation.page
            : citation.page
        let directURLString = "https://static.case.law/\(citation.reporterSlug)/\(citation.volume)/cases/\(paddedPage)-01.json"

        if let directURL = URL(string: directURLString) {
            var req = URLRequest(url: directURL)
            req.timeoutInterval = 15
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            if let (data, response) = try? await requestLoader(req),
               let http = response as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let parsed = parseHarvardCAPCaseSummary(from: data, jsonURL: directURLString) {
                return [parsed]
            }
        }

        // Fall back to volume metadata when page numbering has multiple opinions or different suffix
        let metaURLString = "https://static.case.law/\(citation.reporterSlug)/\(citation.volume)/CasesMetadata.json"
        guard let metaURL = URL(string: metaURLString) else { return [] }
        var metaReq = URLRequest(url: metaURL)
        metaReq.timeoutInterval = 20
        metaReq.setValue("application/json", forHTTPHeaderField: "Accept")
        let (metaData, metaResp) = try await requestLoader(metaReq)
        guard let http = metaResp as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let list = try? JSONSerialization.jsonObject(with: metaData) as? [[String: Any]] else {
            return []
        }

        let matches = list.filter { item in
            let first = (item["first_page"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return first == citation.page
        }
        return matches.compactMap { item in
            guard let fileName = item["file_name"] as? String, !fileName.isEmpty else { return nil }
            let jsonURL = "https://static.case.law/\(citation.reporterSlug)/\(citation.volume)/cases/\(fileName).json"
            let name = nonEmpty(item["name_abbreviation"] as? String)
                ?? nonEmpty(item["name"] as? String)
                ?? "\(citation.volume) \(citation.reporterDisplay) \(citation.page)"
            let date = nonEmpty(item["decision_date"] as? String) ?? ""
            let court = ((item["court"] as? [String: Any])?["name"] as? String) ?? "Published Reporter"
            let cites = ((item["citations"] as? [[String: Any]]) ?? []).compactMap { $0["cite"] as? String }
            let citeStr = cites.isEmpty ? "\(citation.volume) \(citation.reporterDisplay) \(citation.page)" : cites.joined(separator: ", ")
            let webURL = "https://case.law/caselaw/?reporter=\(citation.reporterSlug)&volume=\(citation.volume)&case=\(fileName)"
            return PublicCaseSearchResult(
                id: "cap-\(item["id"] as? Int ?? fileName.hashValue)",
                caseName: name,
                citation: citeStr,
                court: court,
                dateFiled: date,
                summary: "Harvard Caselaw Access Project (unrestricted public-domain archive)",
                sourceURL: webURL,
                pdfURL: nil,
                caseJSONURL: jsonURL,
                source: .harvardCAP
            )
        }
    }

    public static func searchLibraryOfCongressUSReports(
        query: String,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> [PublicCaseSearchResult] {
        var components = URLComponents(string: "https://www.loc.gov/collections/united-states-reports/")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "fo", value: "json"),
            URLQueryItem(name: "c", value: "12"),
        ]
        guard let url = components.url else { throw URLError(.badURL) }

        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await requestLoader(req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return []
        }
        return parseLibraryOfCongressResults(from: data)
    }

    public static func parseLibraryOfCongressResults(from data: Data) -> [PublicCaseSearchResult] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["results"] as? [[String: Any]] else {
            return []
        }

        return rows.compactMap { row -> PublicCaseSearchResult? in
            let rawTitle = nonEmpty(row["title"] as? String) ?? ""
            guard !rawTitle.isEmpty else { return nil }
            let cleanTitle = rawTitle
                .replacingOccurrences(of: "U.S. Reports: ", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ."))
            let sourceURL = nonEmpty(row["url"] as? String) ?? "https://www.loc.gov/collections/united-states-reports/"
            let date = nonEmpty(row["date"] as? String) ?? ""
            let descriptions = (row["description"] as? [String]) ?? []
            let summary = descriptions.joined(separator: " · ")

            let resources = (row["resources"] as? [[String: Any]]) ?? []
            let pdfURL = resources.compactMap { nonEmpty($0["pdf"] as? String) }.first
            guard pdfURL != nil else { return nil }

            let citationMatch = extractUSCitation(from: cleanTitle) ?? ""
            return PublicCaseSearchResult(
                id: "loc-\(sourceURL)",
                caseName: cleanTitle,
                citation: citationMatch,
                court: "Supreme Court of the United States",
                dateFiled: date,
                summary: summary,
                sourceURL: sourceURL,
                pdfURL: pdfURL,
                caseJSONURL: nil,
                source: .libraryOfCongress
            )
        }
    }

    public static func fetchOpinionPDFData(
        for result: PublicCaseSearchResult,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> (pdfData: Data, document: PublicOpinionDocument?) {
        if let pdfURLString = result.pdfURL, let pdfURL = URL(string: pdfURLString) {
            var req = URLRequest(url: pdfURL)
            req.timeoutInterval = 30
            let (data, response) = try await requestLoader(req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode), !data.isEmpty else {
                throw NSError(domain: "PublicReporter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not download the official U.S. Reports PDF."])
            }
            return (data, nil)
        }

        if let jsonURLString = result.caseJSONURL, let jsonURL = URL(string: jsonURLString) {
            var req = URLRequest(url: jsonURL)
            req.timeoutInterval = 20
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await requestLoader(req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw NSError(domain: "PublicReporter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not fetch opinion JSON from Harvard Case.law archive."])
            }
            let doc = try parseHarvardCAPOpinionDocument(from: data, fallback: result)
            let pdfData = try OpinionPDFRenderer.renderPDF(from: doc)
            return (pdfData, doc)
        }

        throw NSError(domain: "PublicReporter", code: -1, userInfo: [NSLocalizedDescriptionKey: "No downloadable opinion source found for this entry."])
    }

    // MARK: - Harvard CAP JSON Parsers

    public static func parseHarvardCAPCaseSummary(from data: Data, jsonURL: String) -> PublicCaseSearchResult? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let name = nonEmpty(json["name_abbreviation"] as? String)
            ?? nonEmpty(json["name"] as? String)
            ?? "Untitled Opinion"
        let date = nonEmpty(json["decision_date"] as? String) ?? ""
        let court = ((json["court"] as? [String: Any])?["name"] as? String) ?? "Published Reporter"
        let cites = ((json["citations"] as? [[String: Any]]) ?? []).compactMap { $0["cite"] as? String }
        let citeStr = cites.joined(separator: ", ")
        let webURL = jsonURL.replacingOccurrences(of: "https://static.case.law", with: "https://case.law/caselaw")
        return PublicCaseSearchResult(
            id: "cap-\(json["id"] as? Int ?? jsonURL.hashValue)",
            caseName: name,
            citation: citeStr,
            court: court,
            dateFiled: date,
            summary: "Harvard Caselaw Access Project (unrestricted public-domain archive)",
            sourceURL: webURL,
            pdfURL: nil,
            caseJSONURL: jsonURL,
            source: .harvardCAP
        )
    }

    public static func parseHarvardCAPOpinionDocument(
        from data: Data,
        fallback: PublicCaseSearchResult
    ) throws -> PublicOpinionDocument {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let casebody = json["casebody"] as? [String: Any] else {
            throw NSError(domain: "PublicReporter", code: -2, userInfo: [NSLocalizedDescriptionKey: "Unexpected Harvard Case.law opinion format."])
        }

        let name = nonEmpty(json["name_abbreviation"] as? String)
            ?? nonEmpty(json["name"] as? String)
            ?? fallback.caseName
        let date = nonEmpty(json["decision_date"] as? String) ?? fallback.dateFiled
        let court = ((json["court"] as? [String: Any])?["name"] as? String) ?? fallback.court
        let cites = ((json["citations"] as? [[String: Any]]) ?? []).compactMap { $0["cite"] as? String }
        let citationText = cites.isEmpty ? fallback.citation : cites.joined(separator: ", ")
        let judges = ((casebody["judges"] as? [String]) ?? []).joined(separator: "; ")

        let rawOpinions = (casebody["opinions"] as? [[String: Any]]) ?? []
        var sections: [PublicOpinionSection] = []

        if let headMatter = nonEmpty(casebody["head_matter"] as? String) {
            sections.append(PublicOpinionSection(roleLabel: "Reporter Headmatter", author: "", text: headMatter))
        }

        for op in rawOpinions {
            let text = nonEmpty(op["text"] as? String) ?? ""
            guard !text.isEmpty else { continue }
            let rawType = (op["type"] as? String ?? "majority").lowercased()
            let roleLabel: String
            if rawType.contains("dissent") {
                roleLabel = "Dissent"
            } else if rawType.contains("concur") {
                roleLabel = "Concurrence"
            } else {
                roleLabel = "Majority"
            }
            let author = nonEmpty(op["author"] as? String) ?? ""
            sections.append(PublicOpinionSection(roleLabel: roleLabel, author: author, text: text))
        }

        guard !sections.isEmpty else {
            throw NSError(domain: "PublicReporter", code: -2, userInfo: [NSLocalizedDescriptionKey: "No readable opinion text found in this case record."])
        }

        return PublicOpinionDocument(
            caseName: name,
            citation: citationText,
            court: court,
            decisionDate: date,
            sourceURL: fallback.sourceURL,
            judges: judges,
            sections: sections,
            attributionNotice: "Retrieved from Harvard Caselaw Access Project (static.case.law, unrestricted public domain). Public opinion access does not verify subsequent appellate history."
        )
    }

    private static func extractUSCitation(from text: String) -> String? {
        let pattern = #"\b\d+\s+U\.S\.(\s+\([^)]+\))?\s+\d+\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else {
            return nil
        }
        return String(text[range])
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
