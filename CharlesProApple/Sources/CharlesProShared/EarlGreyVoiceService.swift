//
//  EarlGreyVoiceService.swift
//  ChambersMobileBeta
//
//  Created by Charles E Ingram Jr on 11/30/26.
//
import AVFoundation
import SwiftUI

@MainActor
protocol EarlGreyVoiceProvider: AnyObject {
    var isEnabled: Bool { get set }
    var isSpeaking: Bool { get }
    var activeSourceID: String? { get }
    var speakingRate: Float { get set }
    func speak(_ text: String, sourceID: String?)
    func stop()
}

@MainActor
final class EarlGreyVoiceService: NSObject, ObservableObject, EarlGreyVoiceProvider {
    private enum StorageKey {
        static let enabled = "earlGrey.voice.enabled"
        static let voiceID = "earlGrey.voice.selectedIdentifier"
        static let rate = "earlGrey.voice.speakingRate"
    }

    private let synthesizer = AVSpeechSynthesizer()

    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: StorageKey.enabled)
            if !isEnabled { stop() }
        }
    }

    /// Empty string means "Automatic (Best British Voice)".
    @Published var selectedVoiceIdentifier: String {
        didSet {
            UserDefaults.standard.set(selectedVoiceIdentifier, forKey: StorageKey.voiceID)
        }
    }

    @Published var speakingRate: Float {
        didSet {
            UserDefaults.standard.set(speakingRate, forKey: StorageKey.rate)
        }
    }

    @Published private(set) var isSpeaking = false
    @Published private(set) var activeSourceID: String?
    @Published private(set) var availableVoices: [AVSpeechSynthesisVoice] = []

    override init() {
        #if os(macOS)
        let defaultEnabled = false
        #else
        let defaultEnabled = true
        #endif

        if UserDefaults.standard.object(forKey: StorageKey.enabled) == nil {
            self.isEnabled = defaultEnabled
        } else {
            self.isEnabled = UserDefaults.standard.bool(forKey: StorageKey.enabled)
        }

        self.selectedVoiceIdentifier =
            UserDefaults.standard.string(forKey: StorageKey.voiceID) ?? ""

        let savedRate = UserDefaults.standard.float(forKey: StorageKey.rate)
        self.speakingRate = savedRate > 0 ? savedRate : AVSpeechUtteranceDefaultSpeechRate

        super.init()
        synthesizer.delegate = self
        refreshAvailableVoices()
    }

    func refreshAvailableVoices() {
        availableVoices = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted { lhs, rhs in
                if lhs.quality.rawValue != rhs.quality.rawValue {
                    return lhs.quality.rawValue > rhs.quality.rawValue
                }
                return lhs.name < rhs.name
            }
    }

    var recommendedBritishVoices: [AVSpeechSynthesisVoice] {
        availableVoices.filter { $0.language == "en-GB" }
    }

    var otherEnglishVoices: [AVSpeechSynthesisVoice] {
        availableVoices.filter { $0.language != "en-GB" }
    }

    var activeVoice: AVSpeechSynthesisVoice? {
        if !selectedVoiceIdentifier.isEmpty,
           let chosen = availableVoices.first(where: { $0.identifier == selectedVoiceIdentifier }) {
            return chosen
        }
        return bestDefaultBritishVoice()
    }

    func speak(_ text: String, sourceID: String? = nil) {
        guard isEnabled else { return }
        startSpeaking(text, sourceID: sourceID)
    }

    func speakPreview() {
        startSpeaking(
            "Good afternoon. Ready to review your cases whenever you are.",
            sourceID: "voice-preview"
        )
    }

    private var pendingSpeechTask: Task<Void, Never>?

    func stop() {
        pendingSpeechTask?.cancel()
        pendingSpeechTask = nil
        if synthesizer.isSpeaking || synthesizer.isPaused {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        activeSourceID = nil
    }

    // MARK: - Private Helpers

    private func startSpeaking(_ text: String, sourceID: String?) {
        let cleaned = sanitizeForSpeech(text)
        guard !cleaned.isEmpty else { return }

        stop()

        let voice = activeVoice
        let rate = speakingRate
        activeSourceID = sourceID
        isSpeaking = true

        pendingSpeechTask = Task { [weak self] in
            await Self.configureAudioSessionOffMainActor()
            guard let self, !Task.isCancelled else { return }

            let utterance = AVSpeechUtterance(string: cleaned)
            utterance.voice = voice
            utterance.rate = rate
            utterance.pitchMultiplier = 0.98
            utterance.postUtteranceDelay = 0.1

            self.synthesizer.speak(utterance)
        }
    }

    private func bestDefaultBritishVoice() -> AVSpeechSynthesisVoice? {
        let preferredNames = ["Daniel", "Arthur", "Oliver", "Jamie"]
        let gbVoices = recommendedBritishVoices

        for tier in [AVSpeechSynthesisVoiceQuality.premium, .enhanced, .default] {
            for name in preferredNames {
                if let match = gbVoices.first(where: { $0.name == name && $0.quality == tier }) {
                    return match
                }
            }
        }
        return gbVoices.first ?? AVSpeechSynthesisVoice(language: "en-GB")
    }

    nonisolated private static func configureAudioSessionOffMainActor() async {
        #if os(iOS)
        await Task.detached(priority: .userInitiated) {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? session.setActive(true)
        }.value
        #endif
    }

    private func sanitizeForSpeech(_ markdown: String) -> String {
        var result = markdown
        result = result.replacingOccurrences(
            of: #"\[([^\]]+)\]\([^)]+\)"#,
            with: "$1",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: #"[`*_#>~]"#,
            with: "",
            options: .regularExpression
        )
        return result
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

extension EarlGreyVoiceService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeSourceID = nil
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeSourceID = nil
        }
    }
}
