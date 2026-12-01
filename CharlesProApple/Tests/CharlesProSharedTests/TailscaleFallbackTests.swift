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

    @Test("Open WebUI SPA HTML at /v1/models auto-routes to /api/models and /api/chat/completions")
    func openWebUIAutoRoutesFromHTMLV1ModelsToAPIChatCompletions() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProOpenWebUI-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let recorder = HostRecorder()
        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            recorder.record(url)
            if url.path == "/v1/models" {
                let html = "<!doctype html><html><head><title>Open WebUI</title></head></html>"
                return (Data(html.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/html"])!)
            }
            if url.path == "/v1/chat/completions" {
                let err = #"{"detail":"Method Not Allowed"}"#
                return (Data(err.utf8), HTTPURLResponse(url: url, statusCode: 405, httpVersion: nil, headerFields: nil)!)
            }
            if url.path == "/api/models" {
                #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-openwebui-test")
                let body = #"{"data":[{"id":"arena-model"},{"id":"charles---law-assistant"},{"id":"qwen3:8b"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
            }
            if url.path == "/api/chat/completions" {
                #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-openwebui-test")
                let replyJSON = #"{"choices":[{"message":{"content":"OK"}}]}"#
                return (Data(replyJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
            }
            return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }

        let config = CharlesProEndpointConfig(
            selectedBackend: .omen,
            omenURL: "https://blessedbook3.taildf04a1.ts.net",
            bearerToken: "sk-openwebui-test"
        )
        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: config
        )

        await store.testConnection()
        #expect(store.connectionStatus == "Earl Grey (HP OMEN): Live generation verified (charles---law-assistant)")
        #expect(recorder.urls.contains { $0.path == "/v1/models" })
        #expect(recorder.urls.contains { $0.path == "/api/models" })
        #expect(recorder.urls.contains { $0.path == "/api/chat/completions" })
        #expect(!recorder.urls.contains { $0.path == "/v1/chat/completions" })

        await store.sendDirectAsk("Summarize the holding.")
        #expect(store.directMessages.last(where: { !$0.isUser })?.text == "OK")
        #expect(store.errorMessage == nil)
    }

    @Test("Open WebUI missing token surfaces clear auth guidance instead of fake model reachability")
    func openWebUIMissingTokenReportsAuthGuidance() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProOpenWebUIAuth-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path == "/v1/models" {
                let html = "<!doctype html><html><body>Open WebUI</body></html>"
                return (Data(html.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "text/html"])!)
            }
            if url.path == "/api/models" {
                let err = #"{"detail":"Not authenticated"}"#
                return (Data(err.utf8), HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
            }
            return (Data(), HTTPURLResponse(url: url, statusCode: 405, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(
                selectedBackend: .omen,
                omenURL: "https://blessedbook3.taildf04a1.ts.net"
            )
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("Models reachable") == false)
        #expect(store.connectionStatus?.contains("Open WebUI authentication required") == true)
        #expect(store.connectionStatus?.contains("Access Token") == true)
    }

    @Test("Open WebUI streamed SSE response is decoded cleanly even when stream=false was requested")
    func openWebUISSEFallbackDecodesCleanly() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProOpenWebUISSE-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path == "/api/models" {
                let body = #"{"data":[{"id":"qwen3:8b"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let sse = """
            data: {"choices":[{"delta":{"content":"<think>reasoning</think>"}}]}

            data: {"choices":[{"delta":{"content":"Duty requires "}}]}

            data: {"choices":[{"delta":{"content":"foreseeable plaintiffs."},"finish_reason":"stop"}]}

            data: [DONE]

            """
            return (Data(sse.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(
                selectedBackend: .omen,
                omenURL: "https://blessedbook3.taildf04a1.ts.net/api/chat/completions",
                bearerToken: "sk-test"
            )
        )

        await store.sendDirectAsk("Who is owed a duty?")
        #expect(store.directMessages.last(where: { !$0.isUser })?.text == "Duty requires foreseeable plaintiffs.")
        #expect(store.errorMessage == nil)
    }

    @Test("Sanitizes pasted Bearer prefix/quotes and flags non-OpenWebUI tokens clearly")
    func sanitizesBearerPrefixAndReportsNonOpenWebUIToken() async {
        #expect(
            CharlesProMobileStore.sanitizedBearerToken(#"  "Bearer sk-abc123"  "#) == "sk-abc123"
        )

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProOpenWebUITokenHint-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path == "/v1/models" {
                let html = "<!doctype html><html><body>Open WebUI</body></html>"
                return (Data(html.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            let err = #"{"detail":"401 Unauthorized"}"#
            return (Data(err.utf8), HTTPURLResponse(url: url, statusCode: 401, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(
                selectedBackend: .omen,
                omenURL: "https://blessedbook3.taildf04a1.ts.net",
                bearerToken: "voice-bridge-secret"
            )
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("sk-... API key") == true)
        #expect(store.connectionStatus?.contains("401 Unauthorized") == true)
    }

    @Test("Probe uses 256 max_tokens budget and explains empty content caused by separate reasoning")
    func probeDiagnosticsHandleReasoningAndMaxTokens() async {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("CharlesProProbeDiag-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let loader: CharlesProMobileStore.RequestLoader = { req in
            let url = req.url!
            if url.path == "/api/models" {
                let body = #"{"data":[{"id":"charles---law-assistant"}]}"#
                return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }
            if let bodyData = req.httpBody,
               let payload = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
               let maxTokens = payload["max_tokens"] as? Int {
                #expect(maxTokens >= 256)
            }
            let replyJSON = #"{"choices":[{"finish_reason":"length","message":{"content":"","reasoning_content":"Thinking..."}}]}"#
            return (Data(replyJSON.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let store = CharlesProMobileStore(
            requestLoader: loader,
            sessionsDirectory: tempDir,
            initialConfig: CharlesProEndpointConfig(
                selectedBackend: .omen,
                omenURL: "https://blessedbook3.taildf04a1.ts.net/api",
                bearerToken: "sk-test"
            )
        )

        await store.testConnection()
        #expect(store.connectionStatus?.contains("separate reasoning field") == true)
        #expect(store.connectionStatus?.contains("finish_reason=length") == true)
    }
}
