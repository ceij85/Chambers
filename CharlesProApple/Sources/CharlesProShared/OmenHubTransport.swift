import Foundation

/// Private service URLs always originate at an HTTPS MagicDNS tailnet host.
/// Service paths are appended only after validating this root.
public enum TailnetEndpoint {
    public static func validated(_ raw: String) throws -> URL {
        guard let c = URLComponents(string: raw), c.scheme?.lowercased() == "https",
              let host = c.host?.lowercased(), host.hasSuffix(".ts.net"),
              host.count > ".ts.net".count, !host.contains(".."),
              host.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-.").contains($0) }),
              c.port == nil || c.port == 443, c.user == nil, c.password == nil,
              c.query == nil, c.fragment == nil, c.path.isEmpty || c.path == "/",
              let root = URL(string: "https://\(host)/") else {
            throw HubError.message("Use an HTTPS Tailscale address: https://<host>.ts.net/")
        }
        return root
    }

    static func validateRequest(_ request: URLRequest) throws {
        guard let url = request.url, var c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.user == nil, c.password == nil, c.fragment == nil else { throw URLError(.badURL) }
        c.path = "/"
        c.query = nil
        _ = try validated(c.string ?? "")
    }
}

enum HubError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}

/// Never forward credentials or uploaded material to a redirect destination.
final class VoiceQADenyRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum OmenHubTransport {
    static func configuration() -> URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        c.httpCookieStorage = nil
        c.httpShouldSetCookies = false
        c.timeoutIntervalForRequest = 360
        c.timeoutIntervalForResource = 900
        c.httpAdditionalHeaders = ["Cache-Control": "no-store"]
        return c
    }

    static func privateSession() -> URLSession {
        URLSession(configuration: configuration(), delegate: VoiceQADenyRedirect(), delegateQueue: nil)
    }

    static func prepare(_ request: URLRequest) -> URLRequest {
        var result = request
        result.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        result.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        return result
    }

    static func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try TailnetEndpoint.validateRequest(request)
        let session = privateSession()
        defer { session.invalidateAndCancel() }
        return try await session.data(for: prepare(request))
    }

    static func check(_ response: URLResponse, data: Data = Data()) throws {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200...299).contains(http.statusCode) else {
            // Do not echo response bodies, which can contain credentials or private prompts.
            let detail = http.statusCode == 401 || http.statusCode == 403
                ? " Check the access key and account permissions."
                : (300...399).contains(http.statusCode) ? " Redirects are refused." : ""
            throw HubError.message("HTTP \(http.statusCode).\(detail)")
        }
    }

    /// Uses AsyncBytes, publishing each SSE event before the HTTP response ends.
    static func stream(_ request: URLRequest, update: @escaping HubStreamUpdate) async throws -> HubReply {
        try TailnetEndpoint.validateRequest(request)
        let session = privateSession()
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: prepare(request))
        try check(response)
        let contentType = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") ?? ""
        if !contentType.lowercased().contains("text/event-stream") {
            var data = Data()
            for try await byte in bytes {
                try Task.checkCancellation()
                guard data.count < 16_000_000 else { throw HubError.message("Reply exceeds the supported size.") }
                data.append(byte)
            }
            let reply = try HubSSEDecoder.buffered(data)
            await update(reply)
            return reply
        }
        var decoder = HubSSEDecoder()
        // AsyncBytes preserves backpressure. Read through LF, keeping fragmented UTF-8 intact.
        var line = Data()
        for try await byte in bytes {
            try Task.checkCancellation()
            line.append(byte)
            guard line.count <= 2_000_000 else { throw HubError.message("Invalid oversized stream event.") }
            if byte == 10 {
                if let reply = try decoder.consume(line) { await update(reply) }
                line.removeAll(keepingCapacity: true)
                if decoder.isDone { break }
            }
        }
        if !line.isEmpty, let reply = try decoder.consume(line) { await update(reply) }
        let result = try decoder.finish()
        await update(result)
        return result
    }
}

public struct HubModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
    public static let lawID = "charles---law-assistant"
    public static let presets = [
        HubModel(id: lawID, name: "Law Assistant"),
        HubModel(id: "earl-fast", name: "Fast"),
        HubModel(id: "earl-deep", name: "Deep")
    ]
    static func label(_ id: String) -> String { presets.first { $0.id == id }?.name ?? id }
    static func migrated(_ id: String) -> String {
        let value = id.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["", "qwen3:8b", "qwen3-8b", "qwen3-30b-a3b"].contains(value.lowercased()) ? lawID : value
    }
}

public struct HubDocumentReference: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let server: String
    public init(id: String, name: String, server: String) { self.id = id; self.name = name; self.server = server }
}

public struct HubReply: Equatable, Sendable {
    public var answer: String
    public var thinking: String
    public var isComplete: Bool
    public init(answer: String = "", thinking: String = "", isComplete: Bool = false) {
        self.answer = answer; self.thinking = thinking; self.isComplete = isComplete
    }
}

public typealias HubStreamUpdate = @Sendable (HubReply) async -> Void
public typealias HubStreamLoader = @Sendable (URLRequest, @escaping HubStreamUpdate) async throws -> HubReply

/// Separates inline thinking even when a tag straddles tokens. An unfinished tag or
/// thinking block is withheld from the visible answer and therefore from speech.
struct HubThinkingText {
    private var pending = ""
    private var inThinking = false
    private(set) var answer = ""
    private(set) var thinking = ""

    mutating func append(_ text: String) {
        pending += text
        while !pending.isEmpty {
            let marker = inThinking ? "</think>" : "<think>"
            if let range = pending.range(of: marker, options: .caseInsensitive) {
                emit(String(pending[..<range.lowerBound]))
                pending = String(pending[range.upperBound...])
                inThinking.toggle()
            } else {
                var held = 0
                for count in 1..<marker.count where pending.lowercased().hasSuffix(String(marker.prefix(count))) {
                    held = count
                }
                emit(String(pending.dropLast(held)))
                pending = String(pending.suffix(held))
                break
            }
        }
    }

    private mutating func emit(_ text: String) {
        if inThinking { thinking += text } else { answer += text }
    }

    static func finalAnswer(_ text: String) -> String {
        var splitter = HubThinkingText()
        splitter.append(text)
        return splitter.answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// SSE framing is independent of HTTP chunk boundaries, supports CRLF, comments,
/// multiline data, JSON replies, reasoning fields, and explicit upstream errors.
struct HubSSEDecoder {
    private var pending = Data()
    private var eventData: [String] = []
    private var eventName = ""
    private var text = HubThinkingText()
    private var explicitThinking = ""
    private var hasFinishReason = false
    private(set) var isDone = false
    private(set) var finishReason: String?

    var reply: HubReply {
        HubReply(answer: text.answer, thinking: explicitThinking + text.thinking, isComplete: isDone || hasFinishReason)
    }

    mutating func consume(_ data: Data) throws -> HubReply? {
        guard !isDone else { return nil }
        pending.append(data)
        guard pending.count <= 2_000_000 else { throw HubError.message("Invalid oversized stream event.") }
        var changed = false
        while let newline = pending.firstIndex(of: 10) {
            var lineData = pending[..<newline]
            if lineData.last == 13 { lineData = lineData.dropLast() }
            guard let line = String(data: lineData, encoding: .utf8) else { throw HubError.message("Invalid UTF-8 stream.") }
            pending.removeSubrange(...newline)
            if line.isEmpty {
                if try dispatch() { changed = true }
                if isDone { break }
            } else if line.hasPrefix("data:") {
                var value = String(line.dropFirst(5))
                if value.hasPrefix(" ") { value.removeFirst() }
                eventData.append(value)
                guard eventData.reduce(0, { $0 + $1.utf8.count }) <= 2_000_000 else {
                    throw HubError.message("Invalid oversized stream event.")
                }
            } else if line.hasPrefix("event:") {
                eventName = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
            }
        }
        return changed ? reply : nil
    }

    private mutating func dispatch() throws -> Bool {
        guard !eventData.isEmpty else { eventName = ""; return false }
        let payload = eventData.joined(separator: "\n")
        eventData.removeAll(keepingCapacity: true)
        let name = eventName
        eventName = ""
        if payload.trimmingCharacters(in: .whitespacesAndNewlines) == "[DONE]" { isDone = true; return true }
        guard let data = payload.data(using: .utf8),
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HubError.message("Malformed event in reply stream.")
        }
        if json["error"] != nil || name == "error" {
            throw HubError.message("The AI server reported an error while streaming. Retry this turn.")
        }
        if let choice = (json["choices"] as? [[String: Any]])?.first {
            let delta = (choice["delta"] as? [String: Any]) ?? (choice["message"] as? [String: Any]) ?? [:]
            explicitThinking += Self.messageText(delta["reasoning_content"] ?? delta["thinking"] ?? delta["reasoning"]) ?? ""
            text.append(Self.messageText(delta["content"]) ?? "")
            if let reason = choice["finish_reason"] as? String, !reason.isEmpty {
                hasFinishReason = true
                finishReason = reason
            }
        }
        return true
    }

    mutating func finish() throws -> HubReply {
        if !pending.isEmpty { _ = try consume(Data("\n".utf8)) }
        if !eventData.isEmpty { _ = try dispatch() }
        guard isDone || hasFinishReason else { throw HubError.message("Reply stream ended early. The partial answer has been kept.") }
        if finishReason == "length" { throw HubError.message("The model reached its output limit. The partial answer has been kept; ask it to continue.") }
        guard !reply.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HubError.message("The model finished without a final answer. Try again or choose another Brain.")
        }
        var result = reply
        result.isComplete = true
        return result
    }

    static func buffered(_ data: Data) throws -> HubReply {
        let wire = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if wire.hasPrefix("data:") || wire.hasPrefix("event:") || wire.hasPrefix(":") {
            var decoder = HubSSEDecoder()
            _ = try decoder.consume(data)
            return try decoder.finish()
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choice = (json["choices"] as? [[String: Any]])?.first,
              let message = choice["message"] as? [String: Any] else {
            throw HubError.message("Unexpected chat response format.")
        }
        var splitter = HubThinkingText()
        splitter.append(messageText(message["content"]) ?? "")
        guard !splitter.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let reason = choice["finish_reason"] as? String ?? "unknown"
            if message["reasoning_content"] != nil || message["thinking"] != nil {
                throw HubError.message("Empty content with separate reasoning field (finish_reason=\(reason)). Try again or choose another Brain.")
            }
            throw HubError.message("The model returned no final answer (finish_reason=\(reason)).")
        }
        if choice["finish_reason"] as? String == "length" { throw HubError.message("The model reached its output limit.") }
        return HubReply(answer: splitter.answer, thinking: (messageText(message["reasoning_content"] ?? message["thinking"]) ?? "") + splitter.thinking, isComplete: true)
    }

    private static func messageText(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let parts = value as? [[String: Any]] {
            return parts.compactMap { part -> String? in
                if let text = part["text"] as? String { return text }
                return (part["text"] as? [String: Any])?["value"] as? String
            }.joined()
        }
        return (value as? [String: Any])?["text"] as? String
    }
}
