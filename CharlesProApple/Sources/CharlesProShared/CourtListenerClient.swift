import Foundation

// MARK: - CourtListener Public Case Law Research Client (REST API v4)
// Explicitly user-invoked public reporter lookup (Free Law Project / CourtListener).
// Requires a free personal CourtListener API token (`Authorization: Token <token>`),
// stored in Keychain (`ChambersKeychain.CredentialAccount.courtListenerToken`).

public struct CourtListenerSearchResult: Identifiable, Codable, Equatable, Sendable {
    public var id: Int { clusterID }
    public let clusterID: Int
    public let caseName: String
    public let citation: String
    public let court: String
    public let dateFiled: String
    public let snippet: String
    public let absoluteURL: String
    public let opinionIDs: [Int]

    public init(
        clusterID: Int,
        caseName: String,
        citation: String,
        court: String,
        dateFiled: String,
        snippet: String,
        absoluteURL: String,
        opinionIDs: [Int] = []
    ) {
        self.clusterID = clusterID
        self.caseName = caseName
        self.citation = citation
        self.court = court
        self.dateFiled = dateFiled
        self.snippet = snippet
        self.absoluteURL = absoluteURL
        self.opinionIDs = opinionIDs
    }

    public var canonicalURLString: String {
        if absoluteURL.lowercased().hasPrefix("http") {
            return absoluteURL
        }
        let path = absoluteURL.hasPrefix("/") ? absoluteURL : "/\(absoluteURL)"
        return "https://www.courtlistener.com\(path)"
    }
}

public struct CourtListenerOpinionSection: Codable, Equatable, Sendable {
    public let roleLabel: String
    public let author: String
    public let text: String

    public init(roleLabel: String, author: String = "", text: String) {
        self.roleLabel = roleLabel
        self.author = author
        self.text = text
    }
}

public struct CourtListenerOpinionDocument: Codable, Equatable, Sendable {
    public let clusterID: Int
    public let caseName: String
    public let citation: String
    public let court: String
    public let decisionDate: String
    public let sourceURL: String
    public let judges: String
    public let sections: [CourtListenerOpinionSection]
    public let attributionNotice: String

    public init(
        clusterID: Int,
        caseName: String,
        citation: String,
        court: String,
        decisionDate: String,
        sourceURL: String,
        judges: String = "",
        sections: [CourtListenerOpinionSection],
        attributionNotice: String = "Retrieved from CourtListener (Free Law Project). Public opinion access does not verify subsequent appellate history or whether a decision remains good law."
    ) {
        self.clusterID = clusterID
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

public enum CourtListenerClient {
    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private static let baseAPI = "https://www.courtlistener.com/api/rest/v4"

    public static func searchOpinions(
        query: String,
        courtFilter: String? = nil,
        token: String,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> [CourtListenerSearchResult] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            throw NSError(domain: "CourtListener", code: -1, userInfo: [NSLocalizedDescriptionKey: "Enter a case name, citation, or legal topic to search."])
        }

        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else {
            throw NSError(
                domain: "CourtListener",
                code: 401,
                userInfo: [NSLocalizedDescriptionKey: "CourtListener API Token required (free account at courtlistener.com). Add your token in Settings → Public Case Law."]
            )
        }

        var components = URLComponents(string: "\(baseAPI)/search/")!
        var items = [
            URLQueryItem(name: "q", value: trimmedQuery),
            URLQueryItem(name: "type", value: "o"),
        ]
        if let court = courtFilter?.trimmingCharacters(in: .whitespacesAndNewlines), !court.isEmpty {
            items.append(URLQueryItem(name: "court", value: court))
        }
        components.queryItems = items
        guard let url = components.url else { throw URLError(.badURL) }

        let data = try await performGET(url: url, token: cleanToken, requestLoader: requestLoader)
        return try parseSearchResults(from: data)
    }

    public static func fetchOpinionDocument(
        for result: CourtListenerSearchResult,
        token: String,
        requestLoader: RequestLoader = { try await URLSession.shared.data(for: $0) }
    ) async throws -> CourtListenerOpinionDocument {
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else {
            throw NSError(
                domain: "CourtListener",
                code: 401,
                userInfo: [NSLocalizedDescriptionKey: "CourtListener API Token required. Add your free token in Settings → Public Case Law."]
            )
        }

        guard let clusterURL = URL(string: "\(baseAPI)/clusters/\(result.clusterID)/") else {
            throw URLError(.badURL)
        }
        let clusterData = try await performGET(url: clusterURL, token: cleanToken, requestLoader: requestLoader)
        let clusterJSON = (try? JSONSerialization.jsonObject(with: clusterData) as? [String: Any]) ?? [:]

        let caseName = nonEmpty(clusterJSON["case_name"] as? String)
            ?? nonEmpty(clusterJSON["case_name_full"] as? String)
            ?? result.caseName
        let dateFiled = nonEmpty(clusterJSON["date_filed"] as? String) ?? result.dateFiled
        let judges = nonEmpty(clusterJSON["judges"] as? String) ?? ""
        let absPath = nonEmpty(clusterJSON["absolute_url"] as? String) ?? result.absoluteURL
        let sourceURL = absPath.lowercased().hasPrefix("http")
            ? absPath
            : "https://www.courtlistener.com\(absPath.hasPrefix("/") ? absPath : "/\(absPath)")"

        let clusterCitations = parseCitationStrings(from: clusterJSON["citations"])
        let citationText = clusterCitations.isEmpty ? result.citation : clusterCitations.joined(separator: ", ")

        let subOpinionIDs = extractOpinionIDs(fromClusterJSON: clusterJSON, fallback: result.opinionIDs)
        var sections: [CourtListenerOpinionSection] = []

        // Cap at 3 opinions per cluster pull to stay comfortably within CourtListener's 5 req/min free limit.
        for opID in subOpinionIDs.prefix(3) {
            guard let opURL = URL(string: "\(baseAPI)/opinions/\(opID)/") else { continue }
            let opData = try await performGET(url: opURL, token: cleanToken, requestLoader: requestLoader)
            if let section = parseOpinionSection(from: opData) {
                sections.append(section)
            }
        }

        if sections.isEmpty {
            let fallbackText = cleanHTMLSnippet(result.snippet)
            guard !fallbackText.isEmpty else {
                throw NSError(
                    domain: "CourtListener",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "CourtListener returned no readable opinion text for this cluster."]
                )
            }
            sections.append(CourtListenerOpinionSection(roleLabel: "Excerpt", text: fallbackText))
        }

        return CourtListenerOpinionDocument(
            clusterID: result.clusterID,
            caseName: caseName,
            citation: citationText,
            court: result.court,
            decisionDate: dateFiled,
            sourceURL: sourceURL,
            judges: judges,
            sections: sections
        )
    }

    // MARK: - Parsing Helpers (Unit-Testable)

    public static func parseSearchResults(from data: Data) throws -> [CourtListenerSearchResult] {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rows = json["results"] as? [[String: Any]] else {
            throw NSError(domain: "CourtListener", code: -2, userInfo: [NSLocalizedDescriptionKey: "Unexpected response from CourtListener search."])
        }

        return rows.compactMap { row -> CourtListenerSearchResult? in
            let clusterID = (row["cluster_id"] as? Int)
                ?? (row["id"] as? Int)
                ?? extractTrailingID(from: row["absolute_url"] as? String)
            guard let clusterID else { return nil }

            let caseName = nonEmpty(row["caseName"] as? String)
                ?? nonEmpty(row["case_name"] as? String)
                ?? "Untitled Opinion"
            let citations = (row["citation"] as? [String]) ?? parseCitationStrings(from: row["citations"])
            let citation = citations.joined(separator: ", ")
            let court = nonEmpty(row["court"] as? String)
                ?? nonEmpty(row["court_citation_string"] as? String)
                ?? nonEmpty(row["court_id"] as? String)
                ?? "Public Reporter"
            let dateFiled = nonEmpty(row["dateFiled"] as? String)
                ?? nonEmpty(row["date_filed"] as? String)
                ?? ""
            let rawSnippet = (row["snippet"] as? String)
                ?? ((row["opinions"] as? [[String: Any]])?.first?["snippet"] as? String)
                ?? ""
            let snippet = cleanHTMLSnippet(rawSnippet)
            let absoluteURL = nonEmpty(row["absolute_url"] as? String) ?? "/opinion/\(clusterID)/"
            let opIDs: [Int] = ((row["opinions"] as? [[String: Any]]) ?? []).compactMap { op in
                op["id"] as? Int
            }

            return CourtListenerSearchResult(
                clusterID: clusterID,
                caseName: caseName,
                citation: citation,
                court: court,
                dateFiled: dateFiled,
                snippet: snippet,
                absoluteURL: absoluteURL,
                opinionIDs: opIDs
            )
        }
    }

    public static func parseOpinionSection(from data: Data) -> CourtListenerOpinionSection? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let rawType = (json["type"] as? String ?? "").lowercased()
        let roleLabel: String
        if rawType.contains("dissent") {
            roleLabel = "Dissent"
        } else if rawType.contains("concur") {
            roleLabel = "Concurrence"
        } else if rawType.contains("combined") {
            roleLabel = "Opinion"
        } else {
            roleLabel = "Majority"
        }

        let author = nonEmpty(json["author_str"] as? String) ?? ""
        let plain = nonEmpty(json["plain_text"] as? String)
        let htmlFallback = nonEmpty(json["html_with_citations"] as? String)
            ?? nonEmpty(json["html"] as? String)
            ?? nonEmpty(json["html_lawbox"] as? String)
            ?? nonEmpty(json["html_columbia"] as? String)
            ?? nonEmpty(json["xml_harvard"] as? String)

        let body: String
        if let plain {
            body = normalizeParagraphs(plain)
        } else if let htmlFallback {
            body = normalizeParagraphs(stripHTMLToPlainText(htmlFallback))
        } else {
            return nil
        }

        guard !body.isEmpty else { return nil }
        return CourtListenerOpinionSection(roleLabel: roleLabel, author: author, text: body)
    }

    public static func stripHTMLToPlainText(_ html: String) -> String {
        var text = html
        let blockBreaks = [
            "</p>", "</div>", "</section>", "</h1>", "</h2>", "</h3>", "</h4>",
            "<br>", "<br/>", "<br />", "</li>", "</blockquote>",
        ]
        for tag in blockBreaks {
            text = text.replacingOccurrences(of: tag, with: "\n\n", options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        let entities: [(String, String)] = [
            ("&nbsp;", " "),
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&sect;", "§"),
            ("&para;", "¶"),
            ("&mdash;", "—"),
            ("&ndash;", "–"),
        ]
        for (entity, replacement) in entities {
            text = text.replacingOccurrences(of: entity, with: replacement)
        }
        return text
    }

    // MARK: - Private HTTP & Parsing Helpers

    private static func performGET(
        url: URL,
        token: String,
        requestLoader: RequestLoader
    ) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 20
        req.setValue("Token \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await requestLoader(req)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "CourtListener", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response from CourtListener."])
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw NSError(
                domain: "CourtListener",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "CourtListener rejected the API Token (HTTP \(http.statusCode)). Verify your free token in Settings → Public Case Law."]
            )
        }
        if http.statusCode == 429 {
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
            let retryHint = retryAfter.map { " Wait \($0)s before retrying." } ?? " Free accounts allow 5 requests/minute."
            throw NSError(
                domain: "CourtListener",
                code: 429,
                userInfo: [NSLocalizedDescriptionKey: "CourtListener rate limit reached (HTTP 429).\(retryHint)"]
            )
        }
        guard (200...299).contains(http.statusCode) else {
            throw NSError(
                domain: "CourtListener",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "CourtListener returned HTTP \(http.statusCode)."]
            )
        }
        return data
    }

    private static func extractOpinionIDs(fromClusterJSON json: [String: Any], fallback: [Int]) -> [Int] {
        if let subURLs = json["sub_opinions"] as? [String] {
            let ids = subURLs.compactMap { extractTrailingID(from: $0) }
            if !ids.isEmpty { return ids }
        }
        return fallback
    }

    private static func extractTrailingID(from rawPath: String?) -> Int? {
        guard let rawPath else { return nil }
        for part in rawPath.split(separator: "/").reversed() {
            if let num = Int(part) {
                return num
            }
        }
        return nil
    }

    private static func parseCitationStrings(from raw: Any?) -> [String] {
        guard let list = raw as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            if let cite = nonEmpty(item["cite"] as? String) { return cite }
            if let vol = item["volume"], let rep = item["reporter"], let page = item["page"] {
                return "\(vol) \(rep) \(page)"
            }
            return nil
        }
    }

    private static func cleanHTMLSnippet(_ raw: String) -> String {
        normalizeParagraphs(stripHTMLToPlainText(raw))
    }

    private static func normalizeParagraphs(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { para in
                para.components(separatedBy: .whitespacesAndNewlines)
                    .filter { !$0.isEmpty }
                    .joined(separator: " ")
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
