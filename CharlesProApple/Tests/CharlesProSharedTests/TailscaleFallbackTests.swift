import CharlesProShared
import Foundation
import Testing

@Suite("Primary -> Fallback Host Failover")
@MainActor
struct TailscaleFallbackTests {
    @Test("Normalizes endpoint base URLs for /v1/models and /v1/chat/completions")
    func normalizesEndpointURLs() {
        #expect(
            CharlesProMobileStore.modelsEndpointURL(from: "https://primary.local/")?.absoluteString
                == "https://primary.local/v1/models"
        )
        #expect(
            CharlesProMobileStore.modelsEndpointURL(from: "https://fallback.local/v1/chat/completions")?.absoluteString
                == "https://fallback.local/v1/models"
        )
        #expect(
            CharlesProMobileStore.chatCompletionsEndpointURL(from: "https://fallback.local/v1")?.absoluteString
                == "https://fallback.local/v1/chat/completions"
        )
        #expect(
            CharlesProMobileStore.shortModelLabel("/cache/models--Qwen--Qwen3-30B-A3B-MLX-4bit/snapshots/abc")
                == "Qwen/Qwen3-30B-A3B-MLX-4bit"
        )
    }

    @Test("Test Connection reports both MacBook Pro 30B and OMEN 8B with discovered model IDs")
    func testConnectionReportsBothHosts() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.host == "primary.local" {
                let body = #"{"data":[{"id":"Qwen3-30B-A3B-MLX-4bit"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            } else {
                let body = #"{"data":[{"id":"Qwen3-8B-4bit"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
        }

        let config = CharlesProEndpointConfig(
            primaryURL: "https://primary.local",
            fallbackURL: "https://fallback.local"
        )
        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: config
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("MacBook Pro (30B): Connected (Qwen3-30B-A3B-MLX-4bit)") == true)
        #expect(store.connectionStatus?.contains("OMEN (8B): Connected (Qwen3-8B-4bit)") == true)
    }

    @Test("Fails over automatically from offline primary host to OMEN 8B fallback")
    func automaticFailoverToOMEN8B() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.host == "primary.local" {
                throw URLError(.cannotConnectToHost)
            }
            if url.path.hasSuffix("/v1/models") {
                let body = #"{"data":[{"id":"Qwen3-8B-OMEN"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let replyJSON = #"{"choices":[{"message":{"content":"<think>checking rule</think>Rule 37(e) requires reasonable steps to preserve ESI."}}]}"#
            return (Data(replyJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let config = CharlesProEndpointConfig(
            primaryURL: "https://primary.local",
            fallbackURL: "https://fallback.local"
        )
        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: config
        )

        await store.sendDirectAsk("What does Rule 37(e) require?")
        let assistantReply = store.directMessages.last(where: { !$0.isUser })
        #expect(assistantReply?.text == "Rule 37(e) requires reasonable steps to preserve ESI.")
        #expect(assistantReply?.engineLabel == "Charles Duo (OMEN)")
        #expect(store.statusMessage == "Responded via Charles Duo (OMEN).")
        #expect(store.errorMessage == nil)
    }
}
