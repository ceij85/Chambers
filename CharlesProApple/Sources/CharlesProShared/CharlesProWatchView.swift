import SwiftUI

#if os(watchOS)

// MARK: - Apple Watch Companion: Socratic Cold-Call Flashcards + Quick Voice Ask Charles
// Purpose-built for a wrist screen: concise retrieval cards + voice dictation to Tailscale host.

public struct CharlesProWatchRootView: View {
    @ObservedObject var store: CharlesProMobileStore
    @State private var revealedQuestionIds: Set<String> = []

    public init(store: CharlesProMobileStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            TabView {
                socraticFlashcardsTab
                quickVoiceAskTab
            }
            .tabViewStyle(.verticalPage)
            .navigationTitle("Charles Pro")
        }
    }

    private var socraticFlashcardsTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let rec = store.selectedRecord {
                    ScholarEyebrow(text: rec.sourceTitle)
                    ForEach(rec.teachingSession.socraticQuestions) { q in
                        let isRevealed = revealedQuestionIds.contains(q.questionId)
                        ScholarCard(padding: 10) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(q.stage)
                                    .font(ScholarType.monoBold)
                                    .foregroundStyle(ScholarPalette.brass)
                                Text(q.prompt)
                                    .font(ScholarType.body)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                if isRevealed {
                                    Text(q.modelGuidance)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(ScholarPalette.inkSecondary)
                                }
                                Button(isRevealed ? "Hide Guidance" : "Reveal Guidance") {
                                    if isRevealed {
                                        revealedQuestionIds.remove(q.questionId)
                                    } else {
                                        revealedQuestionIds.insert(q.questionId)
                                    }
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.brass)
                            }
                        }
                    }
                } else {
                    ScholarCard(padding: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            ScholarEyebrow(text: "Socratic Deck")
                            Text("Sync a case from Charles Pro on iPhone to drill cold-call questions here.")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkSecondary)
                        }
                    }
                }
            }
            .padding(.horizontal, 6)
        }
    }

    private var quickVoiceAskTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ScholarEyebrow(text: "Voice Ask Charles")
                TextField("Dictate question...", text: $store.directPrompt)
                    .font(ScholarType.body)
                Button(store.isBusy ? "Asking..." : "Send") {
                    Task { await store.sendDirectAsk() }
                }
                .disabled(store.isBusy || store.directPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let lastReply = store.directMessages.last(where: { !$0.isUser }) {
                    ScholarCard(accentBorder: ScholarPalette.brass, padding: 10) {
                        Text(lastReply.text)
                            .font(ScholarType.body)
                            .foregroundStyle(ScholarPalette.inkPrimary)
                    }
                } else if let err = store.errorMessage {
                    Text(err)
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.warning)
                }
            }
            .padding(.horizontal, 6)
        }
    }
}
#endif
