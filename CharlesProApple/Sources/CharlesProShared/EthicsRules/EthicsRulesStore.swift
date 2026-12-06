import CryptoKit
import Foundation

// MARK: - ABA Model Rules & Illinois ARDC Rules Store
// Bundles offline structured rule summaries & Illinois distinctions for instant
// keyword search, and checks live official ABA / Illinois Courts / ARDC URLs
// for updates via conditional HTTP headers & content digests.

public struct EthicsPortalSource: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let url: String
}

public struct EthicsRuleItem: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let citation: String
    public let title: String
    public let jurisdiction: String
    public let category: String
    public let keywords: [String]
    public let summary: String
    public let illinoisDistinction: String
    public let sourceURL: String
    public let secondaryURL: String

    public var matchesABAScope: Bool {
        jurisdiction == "ABA" || jurisdiction == "Both"
    }

    public var matchesIllinoisScope: Bool {
        jurisdiction == "Illinois ARDC" || jurisdiction == "Both"
    }
}

public struct EthicsRulesPack: Codable, Sendable {
    public let version: Int
    public let sources: [EthicsPortalSource]
    public let rules: [EthicsRuleItem]
}

public enum EthicsJurisdictionFilter: String, CaseIterable, Identifiable {
    case all = "All Rules"
    case aba = "ABA Model Rules"
    case illinois = "Illinois ARDC"
    public var id: String { rawValue }
}

public enum EthicsUpdateStateKind: String, Codable, Sendable {
    case unchecked
    case upToDate
    case updateAvailable
    case offline

    public var label: String {
        switch self {
        case .unchecked: return "Not Checked"
        case .upToDate: return "Current"
        case .updateAvailable: return "Update Available"
        case .offline: return "Offline"
        }
    }
}

public struct EthicsSourceUpdateStatus: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let url: String
    public var state: EthicsUpdateStateKind
    public var lastCheckedAt: Date?
    public var lastModifiedHeader: String?
    public var etag: String?
    public var contentDigest: String?
    public var note: String?
}

@MainActor
public final class EthicsRulesStore: ObservableObject {
    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    @Published public private(set) var rules: [EthicsRuleItem] = []
    @Published public private(set) var sources: [EthicsPortalSource] = []
    @Published public var selectedRuleId: String?
    @Published public var searchQuery: String = ""
    @Published public var jurisdictionFilter: EthicsJurisdictionFilter = .all
    @Published public private(set) var sourceStatuses: [EthicsSourceUpdateStatus] = []
    @Published public private(set) var isCheckingUpdates: Bool = false
    @Published public var lastUpdateCheckSummary: String?

    private let stateURL: URL
    private let requestLoader: RequestLoader

    public static func loadBundledPack() -> EthicsRulesPack? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "aba_ardc_rules_v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(EthicsRulesPack.self, from: data) else {
            return nil
        }
        return pack
    }

    public init(
        baseDirectory: URL? = nil,
        pack: EthicsRulesPack? = nil,
        requestLoader: RequestLoader? = nil
    ) {
        let dir: URL
        if let baseDirectory {
            dir = baseDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            dir = docs.appendingPathComponent("CharlesProSessions/EthicsRules", isDirectory: true)
        }
        self.stateURL = dir.appendingPathComponent("ethics_updates_v1.json")
        self.requestLoader = requestLoader ?? { req in
            try await URLSession.shared.data(for: req)
        }

        let loaded = pack ?? Self.loadBundledPack()
        self.rules = loaded?.rules ?? []
        self.sources = loaded?.sources ?? [
            EthicsPortalSource(
                id: "aba_toc",
                name: "ABA Model Rules",
                url: "https://www.americanbar.org/groups/professional_responsibility/publications/model_rules_of_professional_conduct/model_rules_of_professional_conduct_table_of_contents/"
            ),
            EthicsPortalSource(
                id: "il_art8",
                name: "IL Supreme Court Art. VIII",
                url: "https://www.illinoiscourts.gov/rules/supreme-court-rules?a=viii"
            ),
            EthicsPortalSource(
                id: "ardc_rules",
                name: "Illinois ARDC Rules",
                url: "https://www.iardc.org/Rules"
            )
        ]
        self.selectedRuleId = self.rules.first?.id
        loadSavedStatuses()
    }

    public var selectedRule: EthicsRuleItem? {
        if let selectedRuleId, let found = rules.first(where: { $0.id == selectedRuleId }) {
            return found
        }
        return filteredRules.first ?? rules.first
    }

    public var hasUpdatesAvailable: Bool {
        sourceStatuses.contains { $0.state == .updateAvailable }
    }

    public var filteredRules: [EthicsRuleItem] {
        Self.search(rules: rules, query: searchQuery, jurisdiction: jurisdictionFilter)
    }

    public static func search(
        rules: [EthicsRuleItem],
        query: String,
        jurisdiction: EthicsJurisdictionFilter
    ) -> [EthicsRuleItem] {
        let scoped = rules.filter { rule in
            switch jurisdiction {
            case .all: return true
            case .aba: return rule.matchesABAScope
            case .illinois: return rule.matchesIllinoisScope
            }
        }

        let tokens = query
            .lowercased()
            .components(separatedBy: CharacterSet.whitespacesAndNewlines)
            .filter { !$0.isEmpty }

        guard !tokens.isEmpty else { return scoped }

        let scored: [(rule: EthicsRuleItem, score: Int)] = scoped.compactMap { rule in
            let citationLower = rule.citation.lowercased()
            let titleLower = rule.title.lowercased()
            let categoryLower = rule.category.lowercased()
            let keywordsLower = rule.keywords.joined(separator: " ").lowercased()
            let summaryLower = rule.summary.lowercased()
            let distinctionLower = rule.illinoisDistinction.lowercased()
            let combined = "\(citationLower) \(titleLower) \(categoryLower) \(keywordsLower) \(summaryLower) \(distinctionLower)"

            var score = 0
            for token in tokens {
                guard combined.contains(token) else { return nil }
                if citationLower.contains(token) { score += 50 }
                if titleLower.contains(token) { score += 30 }
                if keywordsLower.contains(token) { score += 18 }
                if distinctionLower.contains(token) { score += 10 }
                if summaryLower.contains(token) { score += 5 }
            }
            return (rule, score)
        }

        return scored
            .sorted { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score > rhs.score }
                return lhs.rule.citation < rhs.rule.citation
            }
            .map(\.rule)
    }

    public func checkUpdatesIfStale(maxAgeSeconds: TimeInterval = 86_400) async {
        let now = Date()
        let needsCheck = sourceStatuses.isEmpty || sourceStatuses.contains { status in
            guard let checked = status.lastCheckedAt else { return true }
            return now.timeIntervalSince(checked) >= maxAgeSeconds
        }
        guard needsCheck else { return }
        await checkForUpdates(force: false)
    }

    public func checkForUpdates(force: Bool = true) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }

        var updated: [EthicsSourceUpdateStatus] = []
        for src in sources {
            let existing = sourceStatuses.first(where: { $0.id == src.id })
            let next = await fetchSourceStatus(src, previous: existing, force: force)
            updated.append(next)
        }
        sourceStatuses = updated
        persistStatuses()

        let changed = updated.filter { $0.state == .updateAvailable }.count
        let reachable = updated.filter { $0.state == .upToDate || $0.state == .updateAvailable }.count
        if changed > 0 {
            lastUpdateCheckSummary = "\(changed) source update\(changed == 1 ? "" : "s") detected. Review live ABA / ARDC pages below."
        } else if reachable == updated.count {
            lastUpdateCheckSummary = "All \(reachable) official ABA & ARDC sources verified current."
        } else if reachable > 0 {
            lastUpdateCheckSummary = "Checked \(reachable) of \(updated.count) sources; offline entries remain searchable locally."
        } else {
            lastUpdateCheckSummary = "Unable to reach ABA/ARDC servers right now. Offline rules remain searchable."
        }
    }

    public func markSourceReviewed(sourceId: String) {
        guard let idx = sourceStatuses.firstIndex(where: { $0.id == sourceId }) else { return }
        if sourceStatuses[idx].state == .updateAvailable {
            sourceStatuses[idx].state = .upToDate
            sourceStatuses[idx].note = "Reviewed"
            persistStatuses()
        }
    }

    private func fetchSourceStatus(
        _ source: EthicsPortalSource,
        previous: EthicsSourceUpdateStatus?,
        force: Bool
    ) async -> EthicsSourceUpdateStatus {
        guard let url = URL(string: source.url) else {
            return EthicsSourceUpdateStatus(
                id: source.id,
                name: source.name,
                url: source.url,
                state: .offline,
                lastCheckedAt: Date(),
                note: "Invalid source URL"
            )
        }

        var request = URLRequest(url: url, timeoutInterval: 18)
        request.httpMethod = "GET"
        request.cachePolicy = force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy
        request.setValue("ChambersLegalStudy/1.0", forHTTPHeaderField: "User-Agent")
        if let prevEtag = previous?.etag, !prevEtag.isEmpty {
            request.setValue(prevEtag, forHTTPHeaderField: "If-None-Match")
        }
        if let prevMod = previous?.lastModifiedHeader, !prevMod.isEmpty {
            request.setValue(prevMod, forHTTPHeaderField: "If-Modified-Since")
        }

        do {
            let (data, response) = try await requestLoader(request)
            guard let http = response as? HTTPURLResponse else {
                return EthicsSourceUpdateStatus(
                    id: source.id,
                    name: source.name,
                    url: source.url,
                    state: .offline,
                    lastCheckedAt: Date(),
                    lastModifiedHeader: previous?.lastModifiedHeader,
                    etag: previous?.etag,
                    contentDigest: previous?.contentDigest,
                    note: "Unexpected response"
                )
            }

            if http.statusCode == 304 {
                return EthicsSourceUpdateStatus(
                    id: source.id,
                    name: source.name,
                    url: source.url,
                    state: .upToDate,
                    lastCheckedAt: Date(),
                    lastModifiedHeader: previous?.lastModifiedHeader,
                    etag: previous?.etag,
                    contentDigest: previous?.contentDigest,
                    note: "Unchanged (304 Not Modified)"
                )
            }

            guard (200...299).contains(http.statusCode) else {
                return EthicsSourceUpdateStatus(
                    id: source.id,
                    name: source.name,
                    url: source.url,
                    state: .offline,
                    lastCheckedAt: Date(),
                    lastModifiedHeader: previous?.lastModifiedHeader,
                    etag: previous?.etag,
                    contentDigest: previous?.contentDigest,
                    note: "HTTP \(http.statusCode)"
                )
            }

            let newEtag = http.value(forHTTPHeaderField: "ETag")
            let newLastModified = http.value(forHTTPHeaderField: "Last-Modified")
            let digest = Self.normalizedContentDigest(from: data)

            let hasBaseline = (previous?.etag != nil) || (previous?.lastModifiedHeader != nil) || (previous?.contentDigest != nil)
            let changed: Bool = {
                guard hasBaseline else { return false }
                if let newEtag, let oldEtag = previous?.etag {
                    return newEtag != oldEtag
                }
                if let newLastModified, let oldLastModified = previous?.lastModifiedHeader {
                    return newLastModified != oldLastModified
                }
                if let oldDigest = previous?.contentDigest {
                    return digest != oldDigest
                }
                return false
            }()

            return EthicsSourceUpdateStatus(
                id: source.id,
                name: source.name,
                url: source.url,
                state: changed ? .updateAvailable : .upToDate,
                lastCheckedAt: Date(),
                lastModifiedHeader: newLastModified ?? previous?.lastModifiedHeader,
                etag: newEtag ?? previous?.etag,
                contentDigest: digest,
                note: changed ? "Revision detected on live portal" : "Verified current"
            )
        } catch {
            return EthicsSourceUpdateStatus(
                id: source.id,
                name: source.name,
                url: source.url,
                state: .offline,
                lastCheckedAt: Date(),
                lastModifiedHeader: previous?.lastModifiedHeader,
                etag: previous?.etag,
                contentDigest: previous?.contentDigest,
                note: error.localizedDescription
            )
        }
    }

    private static func normalizedContentDigest(from data: Data) -> String {
        // Normalize timestamps/CSRF tokens where HTML embeds dynamic nonces cleanly by stripping <script> blocks
        if var text = String(data: data, encoding: .utf8) {
            text = text.replacingOccurrences(
                of: #"<script[\s\S]*?</script>"#,
                with: "",
                options: .regularExpression
            )
            let cleaned = Data(text.utf8)
            return SHA256.hash(data: cleaned).map { String(format: "%02x", $0) }.joined()
        }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func loadSavedStatuses() {
        if let data = try? Data(contentsOf: stateURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let decoded = try? decoder.decode([EthicsSourceUpdateStatus].self, from: data),
               !decoded.isEmpty {
                sourceStatuses = decoded
                return
            }
        }
        sourceStatuses = sources.map {
            EthicsSourceUpdateStatus(
                id: $0.id,
                name: $0.name,
                url: $0.url,
                state: .unchecked
            )
        }
    }

    private func persistStatuses() {
        do {
            try FileManager.default.createDirectory(
                at: stateURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(sourceStatuses)
            try data.write(to: stateURL, options: .atomic)
        } catch {
            lastUpdateCheckSummary = "Could not persist ethics check state: \(error.localizedDescription)"
        }
    }
}
