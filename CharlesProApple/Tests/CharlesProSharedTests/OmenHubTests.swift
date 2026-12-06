@testable import CharlesProShared
import Foundation
import Testing

private final class HubRequests: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [URLRequest] = []
    func append(_ request: URLRequest) { lock.lock(); defer { lock.unlock() }; values.append(request) }
    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return values }
}

private func hubResponse(_ request: URLRequest, _ object: Any, status: Int = 200) throws -> (Data, URLResponse) {
    (try JSONSerialization.data(withJSONObject: object), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
}

private func hubModels(_ request: URLRequest) throws -> (Data, URLResponse) {
    try hubResponse(request, ["data": HubModel.presets.map { ["id": $0.id] } + [["id": "qwen4:latest", "name": "Qwen4"]]])
}

private func hubEvent(_ delta: [String: Any], finish: String? = nil) throws -> Data {
    var choice: [String: Any] = ["delta": delta]
    if let finish { choice["finish_reason"] = finish }
    let json = try JSONSerialization.data(withJSONObject: ["choices": [choice]])
    return Data("data: ".utf8) + json + Data("\r\n\r\n".utf8)
}

@Suite("OMEN Qwen4 protocol and security")
struct OmenProtocolTests {
    @Test("Tailnet roots reject non-HTTPS, non-tailnet, credentials, ports, paths and queries")
    func tailnetValidation() throws {
        #expect(try TailnetEndpoint.validated("https://blessedbook3.taildf04a1.ts.net").absoluteString == "https://blessedbook3.taildf04a1.ts.net/")
        for address in ["http://omen.ts.net", "https://ts.net", "https://omen.ts.net.evil.test",
                        "https://omen.local", "https://100.64.1.2", "https://user:secret@omen.ts.net",
                        "https://omen.ts.net:3000", "https://omen.ts.net/path", "https://omen.ts.net?token=private",
                        "https://omen.ts.net/#fragment", "https://bad..ts.net"] {
            #expect(throws: (any Error).self) { try TailnetEndpoint.validated(address) }
        }
    }

    @Test("Private sessions are ephemeral, uncached, cookie-free and deny every redirect")
    func privateSessionContract() async {
        let config = OmenHubTransport.configuration()
        #expect(config.urlCache == nil)
        #expect(config.httpCookieStorage == nil)
        #expect(!config.httpShouldSetCookies)
        #expect(config.timeoutIntervalForRequest >= 300)
        #expect(config.timeoutIntervalForResource >= 300)
        let request = OmenHubTransport.prepare(URLRequest(url: URL(string: "https://omen.ts.net/api/models")!))
        #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        #expect(request.cachePolicy == .reloadIgnoringLocalAndRemoteCacheData)
        let session = OmenHubTransport.privateSession()
        defer { session.invalidateAndCancel() }
        let delegate = VoiceQADenyRedirect()
        let task = session.dataTask(with: request)
        for status in [301, 302, 303, 307, 308] {
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Location": "https://evil.test/"])!
            await withCheckedContinuation { continuation in
                delegate.urlSession(session, task: task, willPerformHTTPRedirection: response, newRequest: URLRequest(url: URL(string: "https://evil.test/")!)) { redirected in
                    #expect(redirected == nil)
                    continuation.resume()
                }
            }
            #expect(throws: (any Error).self) { try OmenHubTransport.check(response) }
        }
    }

    @Test("SSE survives arbitrary UTF-8 and think-tag fragmentation and publishes before completion")
    func fragmentedSSE() throws {
        let wire = Data(": keepalive\r\n\r\n".utf8)
            + (try hubEvent(["reasoning_content": "Check the rule. "]))
            + (try hubEvent(["content": "<thi"]))
            + (try hubEvent(["content": "nk>Private thought</th"]))
            + (try hubEvent(["content": "ink>Duty café "]))
            + (try hubEvent(["content": "⚖️ applies."], finish: "stop"))
            + Data("data: [DONE]\r\n\r\n".utf8)
        var decoder = HubSSEDecoder()
        var snapshots: [HubReply] = []
        for byte in wire { if let update = try decoder.consume(Data([byte])) { snapshots.append(update) } }
        let final = try decoder.finish()
        #expect(final.answer == "Duty café ⚖️ applies.")
        #expect(final.thinking == "Check the rule. Private thought")
        #expect(snapshots.contains { $0.answer == "Duty café " && !$0.isComplete })
        #expect(snapshots.allSatisfy { !$0.answer.contains("Private") && !$0.answer.contains("<thi") })
    }

    @Test("SSE handles multiline JSON, trailing events, thinking fields and content arrays")
    func multilineAndTrailingSSE() throws {
        var decoder = HubSSEDecoder()
        _ = try decoder.consume(Data("event: message\ndata: {\"choices\":[{\"delta\":{\"thinking\":\"Review.\",\ndata: \"content\":[{\"type\":\"text\",\"text\":\"Final\"}]},\"finish_reason\":\"stop\"}]}".utf8))
        let reply = try decoder.finish()
        #expect(reply.answer == "Final")
        #expect(reply.thinking == "Review.")
    }

    @Test("Truncated, malformed, error and length-limited streams fail with partial content retained")
    func interruptedStreams() throws {
        for tail in [Data(), Data("event: error\ndata: {\"error\":\"upstream failure\"}\n\n".utf8),
                     Data("data: not-json\n\n".utf8), try hubEvent([:], finish: "length")] {
            var decoder = HubSSEDecoder()
            _ = try decoder.consume(try hubEvent(["content": "Partial final text"]))
            #expect(throws: (any Error).self) {
                _ = try decoder.consume(tail)
                _ = try decoder.finish()
            }
            #expect(decoder.reply.answer == "Partial final text")
        }
        #expect(HubThinkingText.finalAnswer("Answer.<think>unfinished private thought") == "Answer.")
        #expect(HubThinkingText.finalAnswer("<think>all thought, no answer") == "")
        #expect(HubThinkingText.finalAnswer("Answer.<thi") == "Answer.")
    }
}

@Suite("OMEN workspace integration")
@MainActor
struct OmenWorkspaceTests {
    private func directory() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("OmenWorkspace-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test("Live model discovery and Law/Fast/Deep switching keep one saved conversation and preset sampling")
    func modelsAndModes() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let requests = HubRequests()
        let loader: CharlesProMobileStore.RequestLoader = { request in
            requests.append(request)
            #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
            if request.url!.path == "/api/models" { return try hubModels(request) }
            #expect(request.url!.path == "/greystone-router/api/chat/completions")
            #expect(request.timeoutInterval >= 300)
            let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
            #expect(body["stream"] as? Bool == true)
            #expect(body["temperature"] == nil && body["tools"] == nil && body["think"] == nil && body["reasoning_effort"] == nil)
            #expect(!String(data: request.httpBody!, encoding: .utf8)!.contains("/no_think"))
            #expect(request.value(forHTTPHeaderField: "X-Greystone-Priority") == ((body["model"] as? String == "earl-deep") ? "specialist" : "interactive"))
            return try hubResponse(request, ["choices": [["message": ["content": "Final answer", "reasoning_content": "Private thinking"]]]])
        }
        let suite = "OmenModels-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir,
                                         initialConfig: CharlesProEndpointConfig(), userDefaults: defaults)
        await store.refreshAvailableModels()
        #expect(store.availableModels.contains { $0.id == "qwen4:latest" })
        #expect(store.selectedModelID == HubModel.lawID)
        await store.sendDirectAsk("First question")
        let id = try #require(store.activeConversationId)
        store.selectModel("earl-fast")
        #expect(store.activeConversationId == id && store.directMessages.count == 2)
        await store.sendDirectAsk("Follow-up")
        store.selectModel("earl-deep")
        await store.sendDirectAsk("Go deeper")
        #expect(store.activeConversationId == id && store.directMessages.count == 6)
        let chatRequests = requests.requests.filter { $0.httpMethod == "POST" }
        let last = try #require(chatRequests.last?.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: last) as? [String: Any])
        let messages = try #require(body["messages"] as? [[String: Any]])
        #expect(messages.contains { $0["content"] as? String == "First question" })
        #expect(!String(data: last, encoding: .utf8)!.contains("Private thinking"))
        let reloaded = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir, userDefaults: defaults)
        #expect(reloaded.directMessages.map(\.id) == store.directMessages.map(\.id))
        #expect(reloaded.directMessages.map(\.text) == store.directMessages.map(\.text))
        #expect(reloaded.directMessages.map(\.thinking) == store.directMessages.map(\.thinking))
        #expect(reloaded.directMessages.map(\.completionState) == store.directMessages.map(\.completionState))
        #expect(reloaded.selectedModelID == "earl-deep")
    }

    @Test("Discovery outages retain selectable presets and still attempt the selected Brain")
    func discoveryFallback() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let loader: CharlesProMobileStore.RequestLoader = { request in
            if request.url!.path.hasSuffix("/models") { return try hubResponse(request, [:], status: 503) }
            let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any])
            #expect(body["model"] as? String == "earl-deep")
            return try hubResponse(request, ["choices": [["message": ["content": "Still works"]]]])
        }
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir,
                                         initialConfig: CharlesProEndpointConfig(omenModel: "earl-deep"))
        await store.refreshAvailableModels()
        #expect(store.availableModels == HubModel.presets)
        await store.sendDirectAsk("Question")
        #expect(store.directMessages.last?.text == "Still works")
    }

    @Test("Tokens appear while stream is open; Stop persists partial text and rejects late updates")
    func streamingAndStop() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let signal = AsyncStream<Void>.makeStream()
        let loader: CharlesProMobileStore.RequestLoader = { try hubModels($0) }
        let stream: HubStreamLoader = { _, update in
            await update(HubReply(answer: "First visible words", thinking: "Private"))
            signal.continuation.yield(())
            do { try await Task.sleep(nanoseconds: 60_000_000_000) } catch { }
            await update(HubReply(answer: "Late update must not replace the partial reply", isComplete: true))
            return HubReply(answer: "Late result", isComplete: true)
        }
        let store = CharlesProMobileStore(requestLoader: loader, streamLoader: stream, sessionsDirectory: dir)
        let task = Task { await store.sendDirectAsk("Long question") }
        defer { task.cancel(); signal.continuation.finish() }
        for await _ in signal.stream { break }
        #expect(store.isBusy)
        #expect(store.directMessages.last?.text == "First visible words")
        #expect(store.directMessages.last?.thinking == "Private")
        #expect(store.directMessages.last?.completionState == "streaming")
        store.cancelDirectAsk()
        await task.value
        #expect(!store.isBusy)
        #expect(store.directMessages.last?.text == "First visible words")
        #expect(store.directMessages.last?.completionState == "stopped")
        let reloaded = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir)
        #expect(reloaded.directMessages.map(\.id) == store.directMessages.map(\.id))
        #expect(reloaded.directMessages.map(\.text) == store.directMessages.map(\.text))
        #expect(reloaded.directMessages.map(\.thinking) == store.directMessages.map(\.thinking))
        #expect(reloaded.directMessages.map(\.completionState) == store.directMessages.map(\.completionState))
    }

    @Test("Image MIME parts and processed Open WebUI file IDs survive model changes and relaunch")
    func imagesAndDoclingFiles() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let pdfURL = dir.appendingPathComponent("Legal brief.pdf")
        try Data("%PDF-1.7\nTest table".utf8).write(to: pdfURL)
        let requests = HubRequests()
        let loader: CharlesProMobileStore.RequestLoader = { request in
            requests.append(request)
            let path = request.url!.path
            if path.hasSuffix("/models") { return try hubModels(request) }
            if path == "/api/v1/files/" || path == "/api/v1/files" {
                #expect(request.httpMethod == "POST")
                #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
                #expect(String(data: request.httpBody!, encoding: .utf8)?.contains("%PDF-1.7") == true)
                return try hubResponse(request, ["id": "file-test-1"])
            }
            if path == "/api/v1/files/file-test-1/process/status" { return try hubResponse(request, ["status": "completed"]) }
            return try hubResponse(request, ["choices": [["message": ["content": "The table has two columns."]]]])
        }
        let config = CharlesProEndpointConfig(omenURL: "https://blessedbook3.taildf04a1.ts.net/greystone-router", bearerToken: "sk-test-only")
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir, initialConfig: config)
        await store.uploadDocument(from: pdfURL)
        #expect(store.pendingDocuments.count == 1, "\(store.documentUploadStatus ?? "no upload status")")
        let png = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])
        store.attachImage(png, label: "Diagram.png")
        await store.sendDirectAsk("Read this diagram and brief")
        #expect(store.pendingDocuments.isEmpty)
        let chat = try #require(requests.requests.last { $0.url!.path == "/greystone-router/api/chat/completions" })
        let body = try #require(JSONSerialization.jsonObject(with: chat.httpBody!) as? [String: Any])
        #expect((body["files"] as? [[String: String]])?.first?["id"] == "file-test-1")
        let messages = try #require(body["messages"] as? [[String: Any]])
        let parts = try #require(messages.last?["content"] as? [[String: Any]])
        let image = parts.first { $0["type"] as? String == "image_url" }?["image_url"] as? [String: String]
        #expect(image?["url"]?.hasPrefix("data:image/png;base64,") == true)
        let reloaded = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir, initialConfig: config)
        #expect(reloaded.directMessages.first?.imageData == png)
        #expect(reloaded.directMessages.first?.documents?.first?.id == "file-test-1")
        reloaded.selectModel("earl-fast")
        await reloaded.sendDirectAsk("Explain the second column")
        let followup = try #require(requests.requests.last?.httpBody)
        #expect(String(data: followup, encoding: .utf8)!.contains("file-test-1"))
        #expect(requests.requests.allSatisfy { $0.url!.host == "blessedbook3.taildf04a1.ts.net" && $0.url!.port == nil })
    }

    @Test("Failed document extraction is never advertised or sent as ready")
    func failedDocument() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("brief.pdf")
        try Data("%PDF-1.7".utf8).write(to: file)
        let loader: CharlesProMobileStore.RequestLoader = { request in
            if request.httpMethod == "POST" { return try hubResponse(request, ["id": "failed-file"]) }
            return try hubResponse(request, ["status": "failed", "error": "Extraction failed"])
        }
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir)
        await store.uploadDocument(from: file)
        #expect(store.pendingDocuments.isEmpty)
        #expect(store.documentUploadStatus?.contains("extraction failed") == true)
    }

    @Test("Chat waits for asynchronous PDF extraction before using the file")
    func pendingDocumentProcessing() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("brief.pdf")
        try Data("%PDF-1.7".utf8).write(to: file)
        let requests = HubRequests()
        let signal = AsyncStream<Void>.makeStream()
        defer { signal.continuation.finish() }
        let loader: CharlesProMobileStore.RequestLoader = { request in
            requests.append(request)
            if request.httpMethod == "POST" { return try hubResponse(request, ["id": "pending-file"]) }
            let polls = requests.requests.filter { $0.url!.path.hasSuffix("/process/status") }.count
            if polls == 1 {
                signal.continuation.yield(())
                return try hubResponse(request, ["status": "pending"])
            }
            return try hubResponse(request, ["status": "completed"])
        }
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir, initialConfig: CharlesProEndpointConfig())
        let upload = Task { await store.uploadDocument(from: file) }
        defer { upload.cancel() }
        for await _ in signal.stream { break }
        #expect(store.isUploadingDocument && store.pendingDocuments.isEmpty)
        await store.sendDirectAsk("Read the pending brief")
        #expect(store.directMessages.isEmpty)
        await upload.value
        #expect(store.pendingDocuments.first?.id == "pending-file")
        #expect(!store.isUploadingDocument)
    }

    @Test("Existing conversation JSON and legacy endpoint settings decode without data migration")
    func legacyCompatibility() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let json = #"{"id":"AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA","isUser":false,"text":"Saved legal analysis","engineLabel":"Earl Grey","timestamp":"2026-12-01T00:00:00Z"}"#
        let message = try decoder.decode(DirectDeskMessage.self, from: Data(json.utf8))
        #expect(message.text == "Saved legal analysis")
        #expect(message.thinking == nil && message.documents == nil && message.completionState == nil)
        let old = #"{"omenURL":"https://blessedbook3.taildf04a1.ts.net","omenModel":"qwen3:8b","bearerToken":"test-token-only"}"#
        let config = try decoder.decode(CharlesProEndpointConfig.self, from: Data(old.utf8))
        #expect(config.omenModel == HubModel.lawID)
        #expect(config.bearerToken == "test-token-only")
        #expect(config.usePriorityRouter)
        // A live model deliberately selected in the new picker must not be
        // mistaken for an old default when its settings are opened again.
        let explicit = CharlesProEndpointConfig(omenModel: "qwen3:8b")
        let reloaded = try decoder.decode(CharlesProEndpointConfig.self, from: JSONEncoder().encode(explicit))
        #expect(reloaded.omenModel == "qwen3:8b")
    }

    @Test("Strict No AI blocks model discovery, uploads, chat and speech without networking")
    func strictNoAI() async throws {
        let dir = try directory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let requests = HubRequests()
        let loader: CharlesProMobileStore.RequestLoader = { request in requests.append(request); return try hubModels(request) }
        let store = CharlesProMobileStore(requestLoader: loader, sessionsDirectory: dir, initialWorkspacePolicy: .strictNoAI)
        await store.refreshAvailableModels()
        await store.uploadDocument(from: dir.appendingPathComponent("missing.pdf"))
        await store.sendDirectAsk("Question")
        await store.speakWithSterling("Final answer", policy: .strictNoAI)
        #expect(requests.requests.isEmpty)
    }

    @Test("Voice speaks only the final answer and validates WAV, auth and no-store headers")
    func voiceFinalAnswer() async throws {
        var spoken: [String] = []
        let requests = HubRequests()
        let loader: SterlingVoiceClient.RequestLoader = { request in
            requests.append(request)
            #expect(request.value(forHTTPHeaderField: "X-Charles-Voice-Token") == "unit-test-voice-token")
            #expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store")
            return (Data("RIFF0000WAVE".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let voice = SterlingVoiceClient(requestLoader: loader, initialConfig: SterlingVoiceConfig(voiceToken: "unit-test-voice-token"), persistToDefaults: false, audioPlaybackHandler: { _, _ in })
        await voice.speak("<think>Never speak this</think>Final answer.<think>unfinished secret", activePolicy: .studyOnly)
        for request in requests.requests {
            let body = try #require(JSONSerialization.jsonObject(with: request.httpBody!) as? [String: String])
            spoken.append(body["text"] ?? "")
        }
        #expect(spoken == ["Final answer."])
        #expect(voice.errorMessage == nil)
    }

    @Test("Voice refuses non-WAV and oversized audio before playback")
    func invalidWAV() async {
        for invalid in [Data("not a wave".utf8), Data("RIFF0000FAKE".utf8), Data(repeating: 0, count: 12_000_001)] {
            let voice = SterlingVoiceClient(requestLoader: { request in
                (invalid, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
            }, initialConfig: SterlingVoiceConfig(voiceToken: "test-only"), persistToDefaults: false,
               audioPlaybackHandler: { _, _ in Issue.record("Invalid WAV reached playback") })
            await voice.speak("Final text", activePolicy: .studyOnly)
            #expect(voice.errorMessage?.contains("Invalid audio payload") == true)
        }
    }
}
