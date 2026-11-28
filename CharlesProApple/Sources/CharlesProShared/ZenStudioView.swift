import Combine
import SwiftUI

// MARK: - Zen Studio (Distraction-Free Legal Study Timer & Calm Focus Room)
// Uses pure SwiftUI + Combine timer over Chambers' luminous Liquid Glass themes.

public enum ZenFocusPreset: String, CaseIterable, Identifiable {
    case pomodoro = "25m Focus"
    case deepBrief = "50m Deep Brief"
    case socraticSprint = "15m Socratic Sprint"
    case resetBreak = "5m Reset"

    public var id: String { rawValue }

    public var seconds: Int {
        switch self {
        case .pomodoro: return 25 * 60
        case .deepBrief: return 50 * 60
        case .socraticSprint: return 15 * 60
        case .resetBreak: return 5 * 60
        }
    }
}

@MainActor
private final class ZenStudioTimerModel: ObservableObject {
    @Published var preset: ZenFocusPreset = .pomodoro
    @Published var remainingSeconds: Int = ZenFocusPreset.pomodoro.seconds
    @Published var isRunning: Bool = false
    @Published var sessionIntention: String = ""
    @Published var completedSessions: Int = 0

    private var timerCancellable: AnyCancellable?

    var progress: Double {
        let total = max(1, preset.seconds)
        return 1.0 - (Double(remainingSeconds) / Double(total))
    }

    var formattedTime: String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    func selectPreset(_ newPreset: ZenFocusPreset) {
        pause()
        preset = newPreset
        remainingSeconds = newPreset.seconds
    }

    func toggleStartPause() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        if remainingSeconds <= 0 {
            remainingSeconds = preset.seconds
        }
        isRunning = true
        timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self else { return }
                if self.remainingSeconds > 0 {
                    self.remainingSeconds -= 1
                } else {
                    self.pause()
                    self.completedSessions += 1
                }
            }
    }

    func pause() {
        isRunning = false
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    func reset() {
        pause()
        remainingSeconds = preset.seconds
    }
}

#if os(iOS) || os(macOS)
public struct ZenStudioView: View {
    @StateObject private var timer = ZenStudioTimerModel()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                ScholarCard {
                    VStack(spacing: 20) {
                        VStack(spacing: 4) {
                            ScholarEyebrow(text: "Calm Focus Sanctuary")
                            Text("Zen Studio")
                                .font(ScholarType.displayTitle)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }

                        // Preset selector
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(ZenFocusPreset.allCases) { preset in
                                    let isSelected = timer.preset == preset
                                    Button {
                                        timer.selectPreset(preset)
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(ScholarType.caption)
                                            .foregroundStyle(isSelected ? Color.white : ChambersEditorialTheme.inkPrimary)
                                            .lineLimit(1)
                                            .fixedSize(horizontal: true, vertical: false)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule().fill(isSelected ? ChambersEditorialTheme.accent : ChambersEditorialTheme.paperSubtle)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // Luminous Focus Ring
                        ZStack {
                            Circle()
                                .stroke(ChambersEditorialTheme.hairline, lineWidth: 10)
                            Circle()
                                .trim(from: 0, to: CGFloat(max(0.0, min(1.0, timer.progress))))
                                .stroke(
                                    ChambersEditorialTheme.accent,
                                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                                )
                                .rotationEffect(.degrees(-90))
                                .animation(.linear(duration: 0.4), value: timer.progress)

                            VStack(spacing: 6) {
                                Text(timer.formattedTime)
                                    .font(.system(size: 46, weight: .light, design: .monospaced))
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                Text(timer.isRunning ? "In Focus" : "Ready")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.accent)
                            }
                        }
                        .frame(width: 220, height: 220)
                        .padding(.vertical, 6)

                        // Controls
                        HStack(spacing: 14) {
                            Button {
                                timer.toggleStartPause()
                            } label: {
                                Label(
                                    timer.isRunning ? "Pause" : "Start Focus",
                                    systemImage: timer.isRunning ? "pause.fill" : "play.fill"
                                )
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(ChambersEditorialTheme.accent))
                            }
                            .buttonStyle(.plain)

                            Button {
                                timer.reset()
                            } label: {
                                Label("Reset", systemImage: "arrow.counterclockwise")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(ChambersEditorialTheme.paperSubtle))
                            }
                            .buttonStyle(.plain)
                        }

                        if timer.completedSessions > 0 {
                            ScholarPill(
                                text: "\(timer.completedSessions) session\(timer.completedSessions == 1 ? "" : "s") completed",
                                tint: ChambersEditorialTheme.verified,
                                monospaced: true
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                ScholarCard {
                    VStack(alignment: .leading, spacing: 8) {
                        ScholarEyebrow(text: "Session Intention")
                        TextField("One concrete goal for this block (e.g., Brief Palsgraf holding + 5 LR drills)...", text: $timer.sessionIntention, axis: .vertical)
                            .font(ScholarType.body)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            .lineLimit(2...4)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(ChambersEditorialTheme.notesCanvasFill)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                                    )
                            )
                    }
                }
            }
            .frame(maxWidth: 640)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }
}
#endif
