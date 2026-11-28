import CharlesProShared
import Foundation
import Testing

@Suite("Step 3 — Sterling British Voice (/parallm-voice)")
@MainActor
struct SterlingVoiceTests {

    @Test("Normalizes bare host URLs, /parallm-voice paths, and /v1 endpoints")
    func normalizesVoiceURLs() {
        #expect(
            SterlingVoiceClient.healthEndpointURL(from: "https://primary.local")?.absoluteString
                == "https://primary.local/parallm-voice/v1/health"
        )
        #expect(
            SterlingVoiceClient.healthEndpointURL(from: "https://fallback.local/parallm-voice/")?.absoluteString
                == "https://fallback.local/parallm-voice/v1/health"
        )
        #expect(
            SterlingVoiceClient.speakEndpointURL(from: "https://fallback.local/parallm-voice/v1/speak")?.absoluteString
                == "https://fallback.local/parallm-voice/v1/speak"
        )
    }

    @Test("Strips markdown and segments long passages on sentence boundaries under 2,000 chars")
    func segmentsLongPassagesCleanly() {
        let longText = """
        <think>internal reasoning</think>
        **What You Nailed:** You identified Cardozo's relational duty standard accurately.
        **What to Sharpen:** Be sure to distinguish Palsgraf's zone-of-danger framing from Andrews's broader proximate cause test in dissent.
        \(String(repeating: "The risk reasonably to be perceived defines the duty to be obeyed in tort law. ", count: 14))
        """
        let segments = SterlingVoiceClient.segmentText(longText, maxCharsPerSegment: 300)
        #expect(segments.count >= 3)
        #expect(segments.allSatisfy { !$0.isEmpty && $0.count <= 2000 })
        #expect(segments.joined(separator: " ").contains("internal reasoning") == false)
        #expect(segments.joined(separator: " ").contains("**") == false)
    }

    @Test("Verify Voice Bridge sends auth header and reports both hosts")
    func testVoiceConnectionReportsBothHosts() async {
        let loader: SterlingVoiceClient.RequestLoader = { req in
            let header = req.value(forHTTPHeaderField: "X-Charles-Voice-Token")
            #expect(header == "unit-test-header")
            let url = req.url!
            let body = #"{"ready":true,"backend":"faster-qwen3-tts-icl-v2-locked"}"#
            return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let voice = SterlingVoiceClient(
            requestLoader: loader,
            initialConfig: SterlingVoiceConfig(
                primaryVoiceURL: "https://primary.local/parallm-voice",
                fallbackVoiceURL: "https://fallback.local/parallm-voice",
                voiceToken: "unit-test-header"
            ),
            persistToDefaults: false
        )

        await voice.testVoiceConnection()
        #expect(voice.statusMessage?.contains("MacBook Pro Voice: Ready (faster-qwen3-tts-icl-v2-locked)") == true)
        #expect(voice.statusMessage?.contains("OMEN Voice: Ready (faster-qwen3-tts-icl-v2-locked)") == true)
    }

    @Test("Fails over from offline primary to OMEN /parallm-voice and plays WAV at 1.06x")
    func failsOverToOMENVoiceAndPlaysWAV() async {
        let fakeWAV = Data("RIFF\u{00}\u{00}\u{00}\u{00}WAVE".utf8)
        let loader: SterlingVoiceClient.RequestLoader = { req in
            let url = req.url!
            if url.host == "primary.local" {
                throw URLError(.cannotConnectToHost)
            }
            #expect(req.httpMethod == "POST")
            #expect(req.value(forHTTPHeaderField: "X-Charles-Voice-Token") == "unit-test-header")
            return (fakeWAV, HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        var playedData: [Data] = []
        var playedRates: [Float] = []

        let voice = SterlingVoiceClient(
            requestLoader: loader,
            initialConfig: SterlingVoiceConfig(
                primaryVoiceURL: "https://primary.local/parallm-voice",
                fallbackVoiceURL: "https://fallback.local/parallm-voice",
                voiceToken: "unit-test-header",
                playbackRate: 1.06
            ),
            persistToDefaults: false,
            audioPlaybackHandler: { data, rate in
                playedData.append(data)
                playedRates.append(rate)
            }
        )

        await voice.speak(
            "Good morning, Charles. Duty is defined by foreseeable risk.",
            sourceID: "msg-1",
            activePolicy: .studyOnly,
            contextLabel: "Palsgraf v. LIRR"
        )

        #expect(playedData.count == 1)
        #expect(playedData.first == fakeWAV)
        #expect(abs((playedRates.first ?? 0) - 1.06) < 0.001)
        #expect(voice.errorMessage == nil)
        #expect(voice.state == .idle)
    }

    @Test("STRICT_NO_AI blocks Sterling voice with zero HTTP requests")
    func strictNoAIBlocksVoiceWithZeroRequests() async {
        final class Counter: @unchecked Sendable {
            var count = 0
        }
        let counter = Counter()
        let loader: SterlingVoiceClient.RequestLoader = { req in
            counter.count += 1
            return (Data(), HTTPURLResponse(url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }

        let voice = SterlingVoiceClient(
            requestLoader: loader,
            initialConfig: SterlingVoiceConfig(
                primaryVoiceURL: "https://primary.local/parallm-voice",
                voiceToken: "unit-test-header"
            ),
            persistToDefaults: false
        )

        await voice.speak(
            "This should never hit the network.",
            activePolicy: .strictNoAI,
            contextLabel: "Exam Assignment"
        )

        #expect(counter.count == 0)
        #expect(voice.errorMessage?.contains("STRICT_NO_AI") == true)
    }
}
