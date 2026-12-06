import Foundation
import Security
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Sterling's British Voice Client (/parallm-voice on port 8792)
// Connects over private Tailscale HTTPS to the selected voice bridge:
//   - GET  <base>/v1/health  (X-Charles-Voice-Token)
//   - POST <base>/v1/speak   ({"text": "..."} -> audio/wav <= 12 MB)
// Enforces STRICT_NO_AI (zero HTTP requests), splits long passages on sentence
// boundaries (<= 2,000 chars per segment), and plays smoothly at 1.06x rate.

public struct SterlingVoiceConfig: Codable, Equatable, Sendable {
    public var primaryVoiceURL: String
    public var fallbackVoiceURL: String
    public var voiceToken: String
    public var playbackRate: Double

    public init(
        primaryVoiceURL: String = "https://blessedbook3.taildf04a1.ts.net/parallm-voice",
        fallbackVoiceURL: String = "",
        voiceToken: String = "",
        playbackRate: Double = 1.06
    ) {
        self.primaryVoiceURL = primaryVoiceURL
        self.fallbackVoiceURL = fallbackVoiceURL
        self.voiceToken = voiceToken
        self.playbackRate = min(max(playbackRate, 0.75), 1.50)
    }
}

public enum SterlingVoiceState: Equatable, Sendable {
    case idle
    case synthesizing(segmentIndex: Int, totalSegments: Int)
    case speaking(segmentIndex: Int, totalSegments: Int)
    case paused(segmentIndex: Int, totalSegments: Int)

    public var isActive: Bool {
        if case .idle = self { return false }
        return true
    }

    public var label: String {
        switch self {
        case .idle: return "Idle"
        case .synthesizing(let i, let n): return "Preparing \(i)/\(n)..."
        case .speaking(let i, let n): return "Speaking \(i)/\(n)"
        case .paused(let i, let n): return "Paused \(i)/\(n)"
        }
    }
}

@MainActor
public final class SterlingVoiceClient: NSObject, ObservableObject {
    @Published public var config: SterlingVoiceConfig
    @Published public var state: SterlingVoiceState = .idle
    @Published public var activeSourceID: String?
    @Published public var statusMessage: String?
    @Published public var errorMessage: String?
    @Published public var isTestingConnection: Bool = false

    public typealias RequestLoader = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    public typealias AudioPlaybackHandler = @MainActor (Data, Float) async throws -> Void

    private static let configKey = "chambers_sterling_voice_config_v1"
    private static let maxWAVBytes = 12_000_000
    private static let maxSegmentChars = 2_000

    private let requestLoader: RequestLoader
    private let customAudioPlayer: AudioPlaybackHandler?
    private let persistToDefaults: Bool
    private var activeTask: Task<Void, Never>?

    #if canImport(AVFoundation)
    private var avPlayer: AVAudioPlayer?
    private var playbackContinuation: CheckedContinuation<Void, Error>?
    #endif

    public var hasConfiguredVoiceHost: Bool {
        !config.primaryVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !config.fallbackVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        requestLoader: RequestLoader? = nil,
        initialConfig: SterlingVoiceConfig? = nil,
        persistToDefaults: Bool = true,
        audioPlaybackHandler: AudioPlaybackHandler? = nil
    ) {
        self.requestLoader = requestLoader ?? { try await OmenHubTransport.data(for: $0) }
        self.persistToDefaults = persistToDefaults
        self.customAudioPlayer = audioPlaybackHandler

        if let initialConfig {
            self.config = initialConfig
        } else if persistToDefaults,
                  let data = UserDefaults.standard.data(forKey: Self.configKey),
                  var decoded = try? JSONDecoder().decode(SterlingVoiceConfig.self, from: data) {
            if let keychainToken = ChambersKeychain.read(.voiceBridgeToken), !keychainToken.isEmpty {
                decoded.voiceToken = keychainToken
            } else if !decoded.voiceToken.isEmpty {
                _ = ChambersKeychain.save(decoded.voiceToken, for: .voiceBridgeToken)
                var scrubbed = decoded
                scrubbed.voiceToken = ""
                if let scrubbedData = try? JSONEncoder().encode(scrubbed) {
                    UserDefaults.standard.set(scrubbedData, forKey: Self.configKey)
                }
            }
            self.config = decoded
        } else {
            var fresh = SterlingVoiceConfig()
            if persistToDefaults,
               let keychainToken = ChambersKeychain.read(.voiceBridgeToken) {
                fresh.voiceToken = keychainToken
            }
            self.config = fresh
        }
        super.init()
        if persistToDefaults && self.config.voiceToken.isEmpty {
            self.config.voiceToken = Self.readLegacyCharlesVoiceToken() ?? ""
        }
    }

    /// Read-only compatibility with the original CharlesVoiceQA credential.
    /// Its account, service, accessibility and value are never updated or deleted.
    private static func readLegacyCharlesVoiceToken() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "dev.parallm.duo.studyqa.charlesvoice",
            kSecAttrAccount as String: "mac-voice-bridge-token",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: - URL Normalization (Supports bare Tailscale host or /parallm-voice path)

    public static func normalizedVoiceBaseURLString(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "https://\(trimmed)"
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if trimmed.hasSuffix("/v1/speak") {
            trimmed = String(trimmed.dropLast("/v1/speak".count))
        } else if trimmed.hasSuffix("/v1/health") {
            trimmed = String(trimmed.dropLast("/v1/health".count))
        } else if trimmed.hasSuffix("/v1") {
            trimmed = String(trimmed.dropLast("/v1".count))
        }
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard !trimmed.isEmpty else { return "" }
        if !trimmed.hasSuffix("/parallm-voice") {
            trimmed += "/parallm-voice"
        }
        return trimmed
    }

    public static func healthEndpointURL(from raw: String) -> URL? {
        let base = normalizedVoiceBaseURLString(raw)
        guard !base.isEmpty else { return nil }
        return URL(string: "\(base)/v1/health")
    }

    public static func speakEndpointURL(from raw: String) -> URL? {
        let base = normalizedVoiceBaseURLString(raw)
        guard !base.isEmpty else { return nil }
        return URL(string: "\(base)/v1/speak")
    }

    // MARK: - Settings Persistence & Health Verification

    public func saveConfig() {
        config.primaryVoiceURL = config.primaryVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.fallbackVoiceURL = config.fallbackVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        config.voiceToken = config.voiceToken.trimmingCharacters(in: .whitespacesAndNewlines)
        config.playbackRate = min(max(config.playbackRate, 0.75), 1.50)

        var persistedConfig = config
        if persistToDefaults {
            _ = ChambersKeychain.save(config.voiceToken, for: .voiceBridgeToken)
            persistedConfig.voiceToken = ""
        }
        if persistToDefaults, let data = try? JSONEncoder().encode(persistedConfig) {
            UserDefaults.standard.set(data, forKey: Self.configKey)
        }
        statusMessage = "Saved Earl Grey voice settings."
        errorMessage = nil
    }

    public func testVoiceConnection() async {
        saveConfig()
        let candidates: [(url: String, label: String)] = [
            (config.primaryVoiceURL, "Primary Voice"),
            (config.fallbackVoiceURL, "Backup Voice")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            statusMessage = "Enter a voice server URL first."
            return
        }

        isTestingConnection = true
        defer { isTestingConnection = false }

        var results: [String] = []
        for candidate in candidates {
            guard let url = Self.healthEndpointURL(from: candidate.url) else {
                results.append("\(candidate.label): Invalid URL")
                continue
            }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8
            req.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            if !config.voiceToken.isEmpty {
                req.setValue(config.voiceToken, forHTTPHeaderField: "X-Charles-Voice-Token")
            }
            do {
                let (data, response) = try await requestLoader(req)
                if let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                    if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let backend = obj["backend"] as? String {
                        results.append("\(candidate.label): Ready (\(backend))")
                    } else {
                        results.append("\(candidate.label): Ready")
                    }
                } else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                    results.append("\(candidate.label): HTTP \(code)")
                }
            } catch {
                results.append("\(candidate.label): \(error.localizedDescription)")
            }
        }
        statusMessage = results.joined(separator: " • ")
    }

    // MARK: - Sentence-Boundary Text Segmentation (Strict <= 2,000 char server limit)

    public static func stripMarkdownForSpeech(_ raw: String) -> String {
        var text = HubThinkingText.finalAnswer(raw)
        text = text.replacingOccurrences(of: "```", with: "")
        text = text.replacingOccurrences(of: "**", with: "")
        text = text.replacingOccurrences(of: "__", with: "")
        text = text.replacingOccurrences(of: "`", with: "")
        text = text.replacingOccurrences(of: #"(?m)^\s*#{1,6}\s+"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?m)^\s*[-*•]\s+"#, with: "", options: .regularExpression)
        return text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func segmentText(_ raw: String, maxCharsPerSegment: Int = 550) -> [String] {
        let cleaned = stripMarkdownForSpeech(raw)
        guard !cleaned.isEmpty else { return [] }

        let limit = min(max(maxCharsPerSegment, 120), maxSegmentChars)
        if cleaned.count <= limit {
            return [cleaned]
        }

        // Split on sentence endings (. ! ?) followed by whitespace
        var sentences: [String] = []
        var current = ""
        for ch in cleaned {
            current.append(ch)
            if (ch == "." || ch == "!" || ch == "?") && current.count >= 24 {
                sentences.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            }
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty {
            sentences.append(current.trimmingCharacters(in: .whitespaces))
        }

        var segments: [String] = []
        var buffer = ""

        func flush() {
            let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                segments.append(trimmed)
            }
            buffer = ""
        }

        for sentence in sentences {
            if sentence.count > limit {
                flush()
                var remaining = sentence[...]
                while !remaining.isEmpty {
                    if remaining.count <= limit {
                        segments.append(String(remaining).trimmingCharacters(in: .whitespaces))
                        break
                    }
                    let cutIdx = remaining.index(remaining.startIndex, offsetBy: limit)
                    let slice = remaining[..<cutIdx]
                    let splitAt = slice.lastIndex(of: " ") ?? cutIdx
                    let piece = String(remaining[..<splitAt]).trimmingCharacters(in: .whitespaces)
                    if !piece.isEmpty { segments.append(piece) }
                    remaining = remaining[splitAt...].drop(while: { $0.isWhitespace })
                }
            } else if !buffer.isEmpty && (buffer.count + sentence.count + 1) > limit {
                flush()
                buffer = sentence
            } else {
                buffer = buffer.isEmpty ? sentence : "\(buffer) \(sentence)"
            }
        }
        flush()
        return segments
    }

    // MARK: - Speak / Pause / Resume / Stop (Gated by STRICT_NO_AI)

    public func speak(
        _ rawText: String,
        sourceID: String? = nil,
        activePolicy: CoursePolicyMode,
        contextLabel: String? = nil
    ) async {
        stop()

        let decision = CoursePolicyGate.evaluate(
            action: .directAsk,
            activeRecordPolicyRaw: activePolicy.rawValue,
            workspacePolicy: activePolicy,
            isCaseAssociated: contextLabel != nil,
            contextLabel: contextLabel
        )
        guard decision.isAllowed else {
            errorMessage = decision.blockedMessage
            statusMessage = "Voice blocked by Strict No AI policy."
            return
        }

        let candidates: [(url: String, label: String)] = [
            (config.primaryVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines), "Primary Voice"),
            (config.fallbackVoiceURL.trimmingCharacters(in: .whitespacesAndNewlines), "Backup Voice")
        ].filter { !$0.url.isEmpty }

        guard !candidates.isEmpty else {
            errorMessage = "Configure a voice server URL in Settings → Earl Grey's Voice first."
            statusMessage = "No voice host configured."
            return
        }

        let segments = Self.segmentText(rawText)
        guard !segments.isEmpty else { return }

        activeSourceID = sourceID
        errorMessage = nil
        setIdleTimerDisabled(true)

        let task = Task { [weak self] in
            guard let self else { return }
            defer {
                self.state = .idle
                self.activeSourceID = nil
                self.setIdleTimerDisabled(false)
            }

            for (index, segment) in segments.enumerated() {
                if Task.isCancelled { return }
                let segNum = index + 1
                self.state = .synthesizing(segmentIndex: segNum, totalSegments: segments.count)
                self.statusMessage = "Earl Grey is preparing segment \(segNum) of \(segments.count)..."

                do {
                    let (wavData, hostLabel) = try await self.synthesizeWithFailover(
                        text: segment,
                        candidates: candidates
                    )
                    if Task.isCancelled { return }
                    self.state = .speaking(segmentIndex: segNum, totalSegments: segments.count)
                    self.statusMessage = "Speaking via \(hostLabel) (\(segNum)/\(segments.count))"
                    try await self.playWAV(wavData, rate: Float(self.config.playbackRate))
                } catch is CancellationError {
                    return
                } catch {
                    self.errorMessage = error.localizedDescription
                    self.statusMessage = "Voice playback stopped."
                    return
                }
            }
            self.statusMessage = "Finished reading."
        }
        activeTask = task
        await task.value
    }

    public func togglePauseResume() {
        #if canImport(AVFoundation)
        guard let player = avPlayer else { return }
        switch state {
        case .speaking(let i, let n):
            player.pause()
            state = .paused(segmentIndex: i, totalSegments: n)
            statusMessage = "Paused (\(i)/\(n))"
        case .paused(let i, let n):
            player.play()
            state = .speaking(segmentIndex: i, totalSegments: n)
            statusMessage = "Resumed (\(i)/\(n))"
        default:
            break
        }
        #endif
    }

    public func stop() {
        activeTask?.cancel()
        activeTask = nil
        #if canImport(AVFoundation)
        avPlayer?.stop()
        avPlayer = nil
        if let cont = playbackContinuation {
            playbackContinuation = nil
            cont.resume(throwing: CancellationError())
        }
        #endif
        state = .idle
        activeSourceID = nil
        setIdleTimerDisabled(false)
    }

    // MARK: - Private Synthesis & Audio Playback

    private func synthesizeWithFailover(
        text: String,
        candidates: [(url: String, label: String)]
    ) async throws -> (Data, String) {
        var lastError = "Could not reach Earl Grey voice bridge."
        for candidate in candidates {
            guard let url = Self.speakEndpointURL(from: candidate.url) else {
                lastError = "\(candidate.label): Invalid URL"
                continue
            }
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.timeoutInterval = 300
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            let cleanToken = config.voiceToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanToken.isEmpty {
                request.setValue(cleanToken, forHTTPHeaderField: "X-Charles-Voice-Token")
            }
            request.httpBody = try JSONSerialization.data(withJSONObject: ["text": text])

            do {
                let (data, response) = try await requestLoader(request)
                guard let http = response as? HTTPURLResponse else {
                    lastError = "\(candidate.label): Invalid response"
                    continue
                }
                guard (200...299).contains(http.statusCode) else {
                    lastError = "\(candidate.label): HTTP \(http.statusCode)"
                    continue
                }
                guard data.count >= 12, data.count <= Self.maxWAVBytes,
                      data.starts(with: Data("RIFF".utf8)), data[8..<12] == Data("WAVE".utf8) else {
                    lastError = "\(candidate.label): Invalid audio payload size"
                    continue
                }
                return (data, candidate.label)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = "\(candidate.label): \(error.localizedDescription)"
            }
        }
        throw NSError(domain: "SterlingVoice", code: -1, userInfo: [NSLocalizedDescriptionKey: lastError])
    }

    private func playWAV(_ data: Data, rate: Float) async throws {
        if let customAudioPlayer {
            try await customAudioPlayer(data, rate)
            return
        }
        #if canImport(AVFoundation)
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
        #endif

        let player = try AVAudioPlayer(data: data)
        player.delegate = self
        player.enableRate = true
        player.rate = rate
        player.prepareToPlay()
        avPlayer = player

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.playbackContinuation = continuation
            if !player.play() {
                self.playbackContinuation = nil
                continuation.resume(throwing: NSError(
                    domain: "SterlingVoice",
                    code: -2,
                    userInfo: [NSLocalizedDescriptionKey: "Could not start audio playback."]
                ))
            }
        }
        #endif
    }

    private func setIdleTimerDisabled(_ disabled: Bool) {
        #if canImport(UIKit) && !os(watchOS)
        UIApplication.shared.isIdleTimerDisabled = disabled
        #endif
    }
}

#if canImport(AVFoundation)
extension SterlingVoiceClient: AVAudioPlayerDelegate {
    nonisolated public func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.avPlayer = nil
            if let cont = self.playbackContinuation {
                self.playbackContinuation = nil
                cont.resume()
            }
        }
    }

    nonisolated public func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            self.avPlayer = nil
            if let cont = self.playbackContinuation {
                self.playbackContinuation = nil
                cont.resume(throwing: error ?? NSError(
                    domain: "SterlingVoice",
                    code: -3,
                    userInfo: [NSLocalizedDescriptionKey: "Audio decode error."]
                ))
            }
        }
    }
}
#endif
