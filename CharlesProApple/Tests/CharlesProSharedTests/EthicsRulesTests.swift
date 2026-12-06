import CharlesProShared
import Foundation
import Testing

@Suite("ABA & Illinois ARDC Ethics Rules")
struct EthicsRulesTests {

    @Test("Bundled ABA & ARDC pack decodes rules and matches multi-keyword queries accurately")
    @MainActor
    func loadsAndSearchesRules() {
        let store = EthicsRulesStore()
        #expect(store.rules.count >= 50)
        #expect(store.sources.count == 3)

        let himmelHits = EthicsRulesStore.search(rules: store.rules, query: "Himmel reporting", jurisdiction: .all)
        #expect(himmelHits.first?.citation == "Rule 8.3")

        let ioltaHits = EthicsRulesStore.search(rules: store.rules, query: "IOLTA escrow", jurisdiction: .illinois)
        #expect(ioltaHits.first?.citation == "Rule 1.15")

        let studentHits = EthicsRulesStore.search(rules: store.rules, query: "711", jurisdiction: .illinois)
        #expect(studentHits.contains { $0.citation.contains("711") })
    }

    @Test("Detects baseline, unchanged re-checks, and upstream revisions across ABA & ARDC portals")
    @MainActor
    func updateCheckerLifecycle() async throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersEthicsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        final class PhaseBox: @unchecked Sendable {
            var etagSuffix = "v1"
        }
        let box = PhaseBox()

        let loader: EthicsRulesStore.RequestLoader = { request in
            let url = try #require(request.url)
            let headers = ["ETag": "\"\(url.host ?? "src")-\(box.etagSuffix)\""]
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: headers
            )!
            return (Data("Rules body \(box.etagSuffix)".utf8), response)
        }

        let store = EthicsRulesStore(baseDirectory: tempRoot, requestLoader: loader)
        await store.checkForUpdates(force: true)

        #expect(store.sourceStatuses.count == 3)
        #expect(store.sourceStatuses.allSatisfy { $0.state == .upToDate })
        #expect(!store.hasUpdatesAvailable)

        // Second check with identical ETag stays up-to-date
        await store.checkForUpdates(force: true)
        #expect(store.sourceStatuses.allSatisfy { $0.state == .upToDate })
        #expect(!store.hasUpdatesAvailable)

        // Upstream portal revision triggers updateAvailable
        box.etagSuffix = "v2"
        await store.checkForUpdates(force: true)
        #expect(store.hasUpdatesAvailable)
        #expect(store.sourceStatuses.allSatisfy { $0.state == .updateAvailable })

        if let firstId = store.sourceStatuses.first?.id {
            store.markSourceReviewed(sourceId: firstId)
            #expect(store.sourceStatuses.first?.state == .upToDate)
        }
    }
}
