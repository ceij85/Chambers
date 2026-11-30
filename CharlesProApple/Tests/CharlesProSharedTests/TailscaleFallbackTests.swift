import CharlesProShared
import Foundation
import Testing

private final class HostRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var visitedURLs: [URL] = []

    var urls: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return visitedURLs
    }

    func record(_ url: URL) {
        lock.lock()
        defer { lock.unlock() }
        visitedURLs.append(url)
    }
}

@Suite("P0 — HP OMEN Inference Independence")
@MainActor
struct TailscaleFallbackTests {
    @Test("Normalizes endpoint base URLs for /v1/models and /v1/chat/completions")
    func normalizesEndpointURLs() {
        #expect(
            CharlesProMobileStore.modelsEndpointURL(from: "https://omen.local/")?.absoluteString
                == "https://omen.local/v1/models"
        )
        #expect(
            CharlesProMobileStore.modelsEndpointURL(from: "https://omen.local/v1/chat/completions")?.absoluteString
                == "https://omen.local/v1/models"
        )
        #expect(
            CharlesProMobileStore.chatCompletionsEndpointURL(from: "https://omen.local/v1")?.absoluteString
                == "https://omen.local/v1/chat/completions"
        )
        #expect(
            CharlesProMobileStore.shortModelLabel("/cache/models--Qwen--Qwen3-8B-4bit/snapshots/abc")
                == "Qwen/Qwen3-8B-4bit"
        )
    }

    @Test("Test Connection verifies live generation on selected OMEN host without contacting Mac")
    func testConnectionVerifiesLiveOMENGeneration() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let recorder = HostRecorder()
        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            recorder.record(url)
            if url.host == "mac.local" {
                throw URLError(.cannotConnectToHost)
            }
            if url.path.hasSuffix("/v1/models") {
                let body = #"{"data":[{"id":"Qwen3-8B-OMEN"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let replyJSON = #"{"choices":[{"message":{"content":"OK"}}]}"#
            return (Data(replyJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let config = CharlesProEndpointConfig(
            selectedBackend: .omen,
            omenURL: "https://omen.local",
            primaryURL: "https://mac.local"
        )
        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: config
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("Live generation verified (Qwen3-8B-OMEN)") == true)
        #expect(recorder.urls.allSatisfy { $0.host == "omen.local" })
        #expect(recorder.urls.contains { $0.path.hasSuffix("/v1/models") })
        #expect(recorder.urls.contains { $0.path.hasSuffix("/v1/chat/completions") })
    }

    @Test("Test Connection flags failure when /v1/models succeeds but live generation fails")
    func testConnectionDoesNotPassOnModelsGetAlone() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path.hasSuffix("/v1/models") {
                let body = #"{"data":[{"id":"Qwen3-8B-OMEN"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            return (Data("Bad Gateway".utf8), HTTPURLResponse(url: url, statusCode: 502, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(selectedBackend: .omen, omenURL: "https://omen.local")
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("Live generation verified") == false)
        #expect(store.connectionStatus?.contains("generation failed") == true)
        #expect(store.connectionStatus?.contains("HTTP 502") == true)
    }

    @Test("Chat routes directly to OMEN with zero requests to Mac even when legacy primaryURL is set")
    func chatRoutesExclusivelyToOMENWithoutTouchingMac() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let recorder = HostRecorder()
        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            recorder.record(url)
            if url.host == "mac.local" {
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
            selectedBackend: .omen,
            omenURL: "https://omen.local",
            primaryURL: "https://mac.local"
        )
        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: config
        )

        await store.sendDirectAsk("What does Rule 37(e) require?")
        let assistantReply = store.directMessages.last(where: { !$0.isUser })
        #expect(assistantReply?.text == "Rule 37(e) requires reasonable steps to preserve ESI.")
        #expect(assistantReply?.engineLabel == "Earl Grey (HP OMEN)")
        #expect(store.statusMessage == "Responded via Earl Grey (HP OMEN).")
        #expect(store.errorMessage == nil)
        #expect(recorder.urls.allSatisfy { $0.host == "omen.local" })
    }

    @Test("Unavailable OMEN returns clear recoverable error without attempting Mac fallback")
    func unavailableOMENReturnsRecoverableErrorWithNoMacFallback() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProMobileTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let recorder = HostRecorder()
        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            recorder.record(url)
            return (Data("Service Unavailable".utf8), HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(
                selectedBackend: .omen,
                omenURL: "https://omen.local",
                primaryURL: "https://mac.local"
            )
        )

        await store.sendDirectAsk("Test when OMEN is stopped")
        #expect(recorder.urls.allSatisfy { $0.host == "omen.local" })
        #expect(store.errorMessage?.contains("Earl Grey (HP OMEN) unavailable") == true)
        #expect(store.errorMessage?.contains("HTTP 503") == true)
        #expect(store.errorMessage?.contains("offline") == true)
    }

    @Test("Selected OMEN backend persists across relaunch and migrates legacy fallbackURL")
    func persistsSelectedBackendAndMigratesLegacyConfig() throws {
        let suiteName = "ChambersOMENPersistTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProPersist-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // 1. Save OMEN backend and verify relaunch restores it
        let store1 = CharlesProMobileStore(
            sessionsDirectory: tempDir,
            userDefaults: defaults
        )
        store1.config.selectedBackend = .omen
        store1.config.omenURL = "https://omen.tailnet.example"
        store1.config.primaryURL = "https://mac.tailnet.example"
        store1.saveConfig()

        let relaunched = CharlesProMobileStore(
            sessionsDirectory: tempDir,
            userDefaults: defaults
        )
        #expect(relaunched.config.selectedBackend == .omen)
        #expect(relaunched.config.omenURL == "https://omen.tailnet.example")
        #expect(relaunched.config.activeInferenceTarget?.url == "https://omen.tailnet.example")

        // 2. Legacy persisted JSON (only primaryURL + fallbackURL, no selectedBackend/omenURL)
        let legacyJSON = #"{"primaryURL":"https://mac.tailnet.example","primaryModel":"Qwen3-30B-A3B-MLX-4bit","fallbackURL":"https://omen-legacy.tailnet.example","fallbackModel":"Qwen3-8B-4bit","bearerToken":""}"#
        let decoded = try JSONDecoder().decode(CharlesProEndpointConfig.self, from: Data(legacyJSON.utf8))
        #expect(decoded.selectedBackend == .omen)
        #expect(decoded.omenURL == "https://omen-legacy.tailnet.example")
        #expect(decoded.activeInferenceTarget?.url == "https://omen-legacy.tailnet.example")
    }
}
