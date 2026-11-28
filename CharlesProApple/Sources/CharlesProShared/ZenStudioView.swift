import Combine
import SwiftUI

// MARK: - Zen Studio (Proven Guided Breathing Protocols + Distraction-Free Focus Timer)
// Uses pure SwiftUI + Combine timers over Chambers' luminous Liquid Glass themes.
// Note: Uses @StateObject (zero @State macros) for full SwiftPM + Xcode compatibility.

public enum ZenStudioMode: String, CaseIterable, Identifiable {
    case breathing = "Breathing"
    case focusTimer = "Focus Timer"
    public var id: String { rawValue }
}

public enum ZenBreathPhaseKind: Equatable, Sendable {
    case inhale
    case topOffInhale
    case holdFull
    case exhale
    case holdEmpty

    public var label: String {
        switch self {
        case .inhale: return "Inhale"
        case .topOffInhale: return "Top-Off Inhale"
        case .holdFull: return "Hold"
        case .exhale: return "Slow Exhale"
        case .holdEmpty: return "Hold Empty"
        }
    }

    public var cue: String {
        switch self {
        case .inhale: return "Breathe in smoothly through your nose."
        case .topOffInhale: return "Take one short second sniff to fully expand."
        case .holdFull: return "Pause softly—keep your shoulders relaxed."
        case .exhale: return "Release slowly and evenly through your mouth."
        case .holdEmpty: return "Rest calmly at the bottom before the next breath."
        }
    }

    public var targetOrbScale: CGFloat {
        switch self {
        case .inhale: return 0.92
        case .topOffInhale: return 1.00
        case .holdFull: return 0.96
        case .exhale: return 0.54
        case .holdEmpty: return 0.54
        }
    }
}

public struct ZenBreathPhase: Equatable, Sendable {
    public let kind: ZenBreathPhaseKind
    public let durationSeconds: Int

    public init(kind: ZenBreathPhaseKind, durationSeconds: Int) {
        self.kind = kind
        self.durationSeconds = durationSeconds
    }
}

public enum ZenBreathingStrategy: String, CaseIterable, Identifiable, Sendable {
    case calming = "4-7-8 Calm"
    case resetting = "Physiological Sigh"
    case grounding = "Coherent 5-6"
    case focusing = "Box Breathing"

    public var id: String { rawValue }

    public var goalTag: String {
        switch self {
        case .calming: return "Calming"
        case .resetting: return "Resetting"
        case .grounding: return "Grounding"
        case .focusing: return "Focusing"
        }
    }

    public var cadenceBadge: String {
        switch self {
        case .calming: return "4 · 7 · 8"
        case .resetting: return "3 + 1 · 6"
        case .grounding: return "5 · 6"
        case .focusing: return "4 · 4 · 4 · 4"
        }
    }

    public var systemImage: String {
        switch self {
        case .calming: return "moon.stars"
        case .resetting: return "wind"
        case .grounding: return "figure.mind.and.body"
        case .focusing: return "scope"
        }
    }

    public var rationale: String {
        switch self {
        case .calming:
            return "Extended 8-second exhale activates the parasympathetic brake to quiet exam or cold-call anxiety."
        case .resetting:
            return "Double inhale + long sigh offloads CO₂ quickly—the fastest autonomic reset between cases or LSAT sections."
        case .grounding:
            return "Smooth, no-hold 5.5 breaths/min cadence steadies heart-rate variability and anchors you in the present."
        case .focusing:
            return "Equal four-part rhythm sharpens executive attention before timed drills, briefing, or oral argument."
        }
    }

    public var defaultRounds: Int {
        switch self {
        case .calming: return 4
        case .resetting: return 5
        case .grounding: return 6
        case .focusing: return 4
        }
    }

    public var phases: [ZenBreathPhase] {
        switch self {
        case .calming:
            return [
                ZenBreathPhase(kind: .inhale, durationSeconds: 4),
                ZenBreathPhase(kind: .holdFull, durationSeconds: 7),
                ZenBreathPhase(kind: .exhale, durationSeconds: 8)
            ]
        case .resetting:
            return [
                ZenBreathPhase(kind: .inhale, durationSeconds: 3),
                ZenBreathPhase(kind: .topOffInhale, durationSeconds: 1),
                ZenBreathPhase(kind: .exhale, durationSeconds: 6)
            ]
        case .grounding:
            return [
                ZenBreathPhase(kind: .inhale, durationSeconds: 5),
                ZenBreathPhase(kind: .exhale, durationSeconds: 6)
            ]
        case .focusing:
            return [
                ZenBreathPhase(kind: .inhale, durationSeconds: 4),
                ZenBreathPhase(kind: .holdFull, durationSeconds: 4),
                ZenBreathPhase(kind: .exhale, durationSeconds: 4),
                ZenBreathPhase(kind: .holdEmpty, durationSeconds: 4)
            ]
        }
    }
}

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
private final class ZenBreathingModel: ObservableObject {
    @Published var strategy: ZenBreathingStrategy = .calming
    @Published var totalRounds: Int = ZenBreathingStrategy.calming.defaultRounds
    @Published var currentRound: Int = 1
    @Published var phaseIndex: Int = 0
    @Published var phaseSecondsRemaining: Int = ZenBreathingStrategy.calming.phases[0].durationSeconds
    @Published var isRunning: Bool = false
    @Published var completedCyclesCount: Int = 0
    @Published var sessionFinished: Bool = false

    private var timerCancellable: AnyCancellable?

    var currentPhase: ZenBreathPhase {
        let phases = strategy.phases
        let safeIdx = min(max(0, phaseIndex), phases.count - 1)
        return phases[safeIdx]
    }

    var orbScale: CGFloat {
        isRunning ? currentPhase.kind.targetOrbScale : 0.62
    }

    var overallProgress: Double {
        let phases = strategy.phases
        let cycleSeconds = max(1, phases.reduce(0) { $0 + $1.durationSeconds })
        let totalSeconds = max(1, cycleSeconds * totalRounds)
        let elapsedBeforeRound = max(0, currentRound - 1) * cycleSeconds
        let elapsedBeforePhase = phases.prefix(phaseIndex).reduce(0) { $0 + $1.durationSeconds }
        let elapsedInPhase = max(0, currentPhase.durationSeconds - phaseSecondsRemaining)
        let elapsed = sessionFinished ? totalSeconds : (elapsedBeforeRound + elapsedBeforePhase + elapsedInPhase)
        return min(1.0, max(0.0, Double(elapsed) / Double(totalSeconds)))
    }

    func selectStrategy(_ newStrategy: ZenBreathingStrategy) {
        pause()
        strategy = newStrategy
        totalRounds = newStrategy.defaultRounds
        reset()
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
        if sessionFinished {
            reset()
        }
        isRunning = true
        timerCancellable = Timer.publish(every: 1.0, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                self?.tick()
            }
    }

    func pause() {
        isRunning = false
        timerCancellable?.cancel()
        timerCancellable = nil
    }

    func reset() {
        pause()
        currentRound = 1
        phaseIndex = 0
        phaseSecondsRemaining = strategy.phases[0].durationSeconds
        sessionFinished = false
    }

    private func tick() {
        if phaseSecondsRemaining > 1 {
            phaseSecondsRemaining -= 1
            return
        }
        let phases = strategy.phases
        if phaseIndex + 1 < phases.count {
            phaseIndex += 1
            phaseSecondsRemaining = phases[phaseIndex].durationSeconds
        } else if currentRound < totalRounds {
            currentRound += 1
            phaseIndex = 0
            phaseSecondsRemaining = phases[0].durationSeconds
        } else {
            pause()
            phaseSecondsRemaining = 0
            sessionFinished = true
            completedCyclesCount += 1
        }
    }
}

@MainActor
private final class ZenStudioTimerModel: ObservableObject {
    @Published var mode: ZenStudioMode = .breathing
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
    @StateObject private var breath = ZenBreathingModel()

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 12) {
                    VStack(spacing: 4) {
                        ScholarEyebrow(text: "Calm Focus Sanctuary")
                        Text("Zen Studio")
                            .font(ScholarType.displayTitle)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    }

                    Picker("Zen Studio Mode", selection: $timer.mode) {
                        ForEach(ZenStudioMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 340)
                }

                switch timer.mode {
                case .breathing:
                    breathingStudioSection
                case .focusTimer:
                    focusTimerSection
                }
            }
            .frame(maxWidth: 740)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Guided Breathing Strategies (Calming, Resetting, Grounding, Focusing)

    private var breathingStudioSection: some View {
        VStack(spacing: 18) {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 220, maximum: 360), spacing: 12)],
                spacing: 12
            ) {
                ForEach(ZenBreathingStrategy.allCases) { strategy in
                    let isSelected = breath.strategy == strategy
                    Button {
                        breath.selectStrategy(strategy)
                    } label: {
                        ScholarCard(
                            accentBorder: isSelected ? ChambersEditorialTheme.accent : nil,
                            padding: 14
                        ) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    ScholarPill(
                                        text: strategy.goalTag.uppercased(),
                                        tint: isSelected ? ChambersEditorialTheme.accent : ChambersEditorialTheme.verified,
                                        monospaced: true
                                    )
                                    Spacer()
                                    Text(strategy.cadenceBadge)
                                        .font(ScholarType.monoBold)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                }

                                HStack(spacing: 6) {
                                    Image(systemName: strategy.systemImage)
                                        .font(.subheadline)
                                        .foregroundStyle(ChambersEditorialTheme.accent)
                                    Text(strategy.rawValue)
                                        .font(ScholarType.cardHeading)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                }

                                Text(strategy.rationale)
                                    .font(ScholarType.caption)
                                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                    .lineSpacing(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            ScholarCard(accentBorder: ChambersEditorialTheme.accent.opacity(0.45)) {
                VStack(spacing: 18) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            ScholarEyebrow(text: breath.strategy.goalTag)
                            Text(breath.strategy.rawValue)
                                .font(ScholarType.sectionTitle)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                        Spacer()
                        ScholarPill(
                            text: breath.sessionFinished
                                ? "COMPLETE"
                                : "ROUND \(breath.currentRound)/\(breath.totalRounds)",
                            tint: breath.sessionFinished ? ChambersEditorialTheme.verified : ChambersEditorialTheme.accent,
                            monospaced: true
                        )
                    }

                    // Animated Breathing Orb + Overall Progress Ring
                    ZStack {
                        Circle()
                            .stroke(ChambersEditorialTheme.hairline, lineWidth: 8)

                        Circle()
                            .trim(from: 0, to: CGFloat(breath.overallProgress))
                            .stroke(
                                ChambersEditorialTheme.verified,
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .animation(.linear(duration: 0.4), value: breath.overallProgress)

                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [
                                        ChambersEditorialTheme.accent.opacity(0.50),
                                        ChambersEditorialTheme.verified.opacity(0.24),
                                        Color.clear
                                    ],
                                    center: .center,
                                    startRadius: 8,
                                    endRadius: 96
                                )
                            )
                            .scaleEffect(breath.orbScale)
                            .animation(
                                .easeInOut(duration: Double(max(1, breath.currentPhase.durationSeconds))),
                                value: breath.orbScale
                            )

                        VStack(spacing: 6) {
                            Text(breath.sessionFinished ? "Reset Complete" : (breath.isRunning ? breath.currentPhase.kind.label : "Ready"))
                                .font(ScholarType.cardHeading)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                            Text(breath.sessionFinished ? "✓" : "\(breath.phaseSecondsRemaining)s")
                                .font(.system(size: 40, weight: .light, design: .monospaced))
                                .foregroundStyle(ChambersEditorialTheme.accent)
                        }
                    }
                    .frame(width: 224, height: 224)
                    .padding(.vertical, 4)

                    Text(breath.sessionFinished
                         ? "Take a quiet moment before returning to your brief or LSAT set."
                         : breath.currentPhase.kind.cue)
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)

                    // Phase Cadence Strip
                    HStack(spacing: 8) {
                        ForEach(Array(breath.strategy.phases.enumerated()), id: \.offset) { idx, phase in
                            let isActive = breath.isRunning && idx == breath.phaseIndex
                            Text("\(phase.kind.label) \(phase.durationSeconds)s")
                                .font(ScholarType.caption)
                                .foregroundStyle(isActive ? Color.white : ChambersEditorialTheme.inkSecondary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule().fill(isActive ? ChambersEditorialTheme.accent : ChambersEditorialTheme.paperSubtle)
                                )
                        }
                    }

                    // Controls + Rounds Stepper
                    HStack(spacing: 14) {
                        Button {
                            breath.toggleStartPause()
                        } label: {
                            Label(
                                breath.isRunning ? "Pause" : (breath.sessionFinished ? "Run Again" : "Start Breathing"),
                                systemImage: breath.isRunning ? "pause.fill" : "play.fill"
                            )
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10)
                            .background(Capsule().fill(ChambersEditorialTheme.accent))
                        }
                        .buttonStyle(.plain)

                        Button {
                            breath.reset()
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

                    Stepper(value: $breath.totalRounds, in: 3...10) {
                        Text("Session Length: \(breath.totalRounds) rounds")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    }
                    .frame(maxWidth: 280)
                    .disabled(breath.isRunning)

                    if breath.completedCyclesCount > 0 {
                        ScholarPill(
                            text: "\(breath.completedCyclesCount) breathing session\(breath.completedCyclesCount == 1 ? "" : "s") completed",
                            tint: ChambersEditorialTheme.verified,
                            monospaced: true
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Distraction-Free Focus Timer

    private var focusTimerSection: some View {
        VStack(spacing: 18) {
            ScholarCard {
                VStack(spacing: 20) {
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
    }
}
#endif
