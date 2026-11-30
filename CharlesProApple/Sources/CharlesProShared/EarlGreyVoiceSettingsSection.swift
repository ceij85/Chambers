//
//  EarlGreyVoiceSettingsSection.swift
//  ChambersMobileBeta
//
//  Created by Charles E Ingram Jr on 11/30/26.
//

import AVFoundation
import SwiftUI

#if os(iOS) || os(macOS)
struct EarlGreyVoiceSettingsSection: View {
    @ObservedObject var voiceService: EarlGreyVoiceService
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section("Earl Grey Voice") {
            Toggle("Enable Voice Playback", isOn: $voiceService.isEnabled)

            if voiceService.isEnabled {
                Picker("Voice", selection: $voiceService.selectedVoiceIdentifier) {
                    Text("Automatic (Best British Voice)")
                        .tag("")

                    if !voiceService.recommendedBritishVoices.isEmpty {
                        Section("British English") {
                            ForEach(voiceService.recommendedBritishVoices, id: \.identifier) { voice in
                                Text(label(for: voice)).tag(voice.identifier)
                            }
                        }
                    }

                    if !voiceService.otherEnglishVoices.isEmpty {
                        Section("Other English Voices") {
                            ForEach(voiceService.otherEnglishVoices, id: \.identifier) { voice in
                                Text(label(for: voice)).tag(voice.identifier)
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Speaking Pace")
                        Spacer()
                        Text(paceDescription)
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $voiceService.speakingRate, in: 0.40...0.60, step: 0.02)
                }

                HStack {
                    Button(voiceService.isSpeaking ? "Stop Preview" : "Test Voice") {
                        if voiceService.isSpeaking {
                            voiceService.stop()
                        } else {
                            voiceService.speakPreview()
                        }
                    }
                }

                DisclosureGroup("Want a smoother, more natural voice?") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Chambers uses the voices installed on your device—no extra accounts or downloads inside the app. If the default voice sounds robotic or uncomfortable, you can install Apple's higher-quality voices for free:")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        #if os(macOS)
                        Text("1. Open **System Settings → Accessibility → Spoken Content**.\n2. Click **System Voice → Manage Voices**.\n3. Search for **Daniel** or **Arthur** (or any accent you prefer) and download the **Enhanced** or **Premium** version.\n4. Return to Chambers and select it above.")
                            .font(.footnote)
                        #else
                        Text("1. Open the **Settings** app → **Accessibility** → **Spoken Content** → **Voices**.\n2. Tap **English** (choose **English (UK)** for British voices, or any accent you prefer).\n3. Download an **Enhanced** or **Premium** voice such as **Daniel (Enhanced)** or **Arthur**.\n4. Return to Chambers—the new voice will appear automatically above.")
                            .font(.footnote)
                        #endif
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                voiceService.refreshAvailableVoices()
            }
        }
    }

    private func label(for voice: AVSpeechSynthesisVoice) -> String {
        let qualitySuffix: String
        switch voice.quality {
        case .premium: qualitySuffix = " · Premium"
        case .enhanced: qualitySuffix = " · Enhanced"
        default: qualitySuffix = ""
        }
        return "\(voice.name) (\(voice.language))\(qualitySuffix)"
    }

    private var paceDescription: String {
        switch voiceService.speakingRate {
        case ..<0.47: return "Measured"
        case 0.54...: return "Brisk"
        default: return "Standard"
        }
    }
}
#endif
