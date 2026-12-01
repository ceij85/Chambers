import Combine
import SwiftUI

// MARK: - Zen Studio (Guided Breathing Protocols + Inviting Focus Studio)
// Pure SwiftUI + Combine timers over Chambers' optical Liquid Glass & Paper themes.
// Designed so explanations, natural invitations, and live actions sit immediately in view.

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
            return "Extended 8-second exhale activates your parasympathetic brake to quiet exam or cold-call nerves."
        case .resetting:
            return "A double inhale followed by a long sigh offloads CO₂ quickly for a fast reset between readings."
        case .grounding:
            return "Smooth, no-hold 5.5 breaths/min cadence steadies heart rate and anchors attention in the room."
        case .focusing:
            return "Equal four-part rhythm clears mental clutter before timed LSAT drills, briefing, or oral argument."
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
    case microStart = "3m Micro-Start"
    case socraticSprint = "15m Sprint"
    case pomodoro = "25m Focus"
    case deepBrief = "50m Deep Brief"
    case resetBreak = "5m Reset"

    public var id: String { rawValue }

    public var seconds: Int {
        switch self {
        case .microStart: return 3 * 60
        case .socraticSprint: return 15 * 60
        case .pomodoro: return 25 * 60
        case .deepBrief: return 50 * 60
        case .resetBreak: return 5 * 60
        }
    }

    public var friendlyNote: String {
        switch self {
        case .microStart: return "Low-friction 3-minute launch just to get ink moving on paper."
        case .socraticSprint: return "Short focused sprint for one case brief step or 5 LSAT questions."
        case .pomodoro: return "Classic 25-minute reading or outlining block with clear closure."
        case .deepBrief: return "Sustained deep work for synthesizing an opinion or full section."
        case .resetBreak: return "Intentional 5-minute step away so you return crisp, not drained."
        }
    }
}

public struct ZenClosedLoopRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let closedAt: Date
    public let stoppedAt: String
    public let nextMicroStep: String
    public let parkedThought: String
    public let focusMinutes: Int
    public let refocusCount: Int

    public init(
        id: UUID = UUID(),
        closedAt: Date = Date(),
        stoppedAt: String,
        nextMicroStep: String,
        parkedThought: String = "",
        focusMinutes: Int,
        refocusCount: Int = 0
    ) {
        self.id = id
        self.closedAt = closedAt
        self.stoppedAt = stoppedAt
        self.nextMicroStep = nextMicroStep
        self.parkedThought = parkedThought
        self.focusMinutes = focusMinutes
        self.refocusCount = refocusCount
    }
}

public enum ZenLoopPersistence {
    private static var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("CharlesProSessions", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("ZenClosedLoops.json")
    }

    public static func loadLoops(from url: URL? = nil) -> [ZenClosedLoopRecord] {
        let target = url ?? fileURL
        guard let data = try? Data(contentsOf: target) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ZenClosedLoopRecord].self, from: data)) ?? []
    }

    public static func saveLoops(_ loops: [ZenClosedLoopRecord], to url: URL? = nil) {
        let target = url ?? fileURL
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(Array(loops.prefix(25))) {
            try? data.write(to: target, options: .atomic)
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
        isRunning ? currentPhase.kind.targetOrbScale : 0.64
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
    @Published var preset: ZenFocusPreset = .microStart
    @Published var remainingSeconds: Int = ZenFocusPreset.microStart.seconds
    @Published var isRunning: Bool = false
    @Published var sessionIntention: String = ""
    @Published var driftPlan: String = "Take one calm breath, look back at my small first step, and begin again."
    @Published var refocusCount: Int = 0
    @Published var completedSessions: Int = 0
    @Published var showLoopClosureCard: Bool = false
    @Published var stoppedAtDraft: String = ""
    @Published var nextMicroStepDraft: String = ""
    @Published var parkedThoughtDraft: String = ""
    @Published var closedLoops: [ZenClosedLoopRecord] = []

    private var timerCancellable: AnyCancellable?

    init() {
        closedLoops = ZenLoopPersistence.loadLoops()
    }

    var latestNextStep: String? {
        closedLoops.first(where: { !$0.nextMicroStep.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.nextMicroStep
    }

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
        showLoopClosureCard = false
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
                    self.stoppedAtDraft = self.sessionIntention
                    self.showLoopClosureCard = true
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
        refocusCount = 0
    }

    func recordGentleRefocus() {
        refocusCount += 1
    }

    func saveLoopClosure() {
        let stopped = stoppedAtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextStep = nextMicroStepDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let parked = parkedThoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stopped.isEmpty || !nextStep.isEmpty || !parked.isEmpty else {
            showLoopClosureCard = false
            return
        }
        let elapsedMins = max(1, (preset.seconds - remainingSeconds) / 60)
        let record = ZenClosedLoopRecord(
            stoppedAt: stopped.isEmpty ? sessionIntention : stopped,
            nextMicroStep: nextStep,
            parkedThought: parked,
            focusMinutes: elapsedMins,
            refocusCount: refocusCount
        )
        closedLoops.insert(record, at: 0)
        ZenLoopPersistence.saveLoops(closedLoops)
        stoppedAtDraft = ""
        nextMicroStepDraft = ""
        parkedThoughtDraft = ""
        sessionIntention = ""
        refocusCount = 0
        showLoopClosureCard = false
    }
}

#if os(iOS) || os(macOS)
public struct ZenStudioView: View {
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    @StateObject private var timer = ZenStudioTimerModel()
    @StateObject private var breath = ZenBreathingModel()

    public init() {}

    private var themeAccent: Color { backdropStyle.themeAccent }

    public var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                invitingHeader

                switch timer.mode {
                case .breathing:
                    breathingStudioSection
                case .focusTimer:
                    focusTimerSection
                }
            }
            .frame(maxWidth: 1080)
            .padding(.horizontal, 24)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
        .chambersKeyboardDismissToolbar()
    }

    // MARK: - Natural-Language Opening & Studio Mode Switcher

    private var invitingHeader: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                ScholarEyebrow(text: "Quiet Study Sanctuary")
                Text("Zen Studio")
                    .font(ScholarType.displayTitle)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                Text(
                    timer.mode == .breathing
                        ? "This space helps quiet mental noise before reading cases or taking timed drills. Pick a breathing pace on the right and follow the glass sphere as it expands and softens."
                        : "Start without overwhelm by naming one tiny concrete step—not the entire assignment. Begin a short block, let the ring hold the time for you, and close the loop when you stop so nothing lingers."
                )
                .font(ScholarType.subhead)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 680)
            }

            Picker("Zen Studio Mode", selection: $timer.mode) {
                ForEach(ZenStudioMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 340)
        }
    }

    // MARK: - Guided Breathing Studio (Orb + Controls Left, Rhythm Guide Right — Above the Fold)

    private var breathingStudioSection: some View {
        let isWide: Bool = {
            #if os(iOS)
            return sizeClass == .regular
            #else
            return true
            #endif
        }()

        return Group {
            if isWide {
                HStack(alignment: .top, spacing: 18) {
                    breathingHeroCard
                        .frame(maxWidth: .infinity)
                    breathingProtocolListCard
                        .frame(width: 360)
                }
            } else {
                VStack(spacing: 16) {
                    breathingHeroCard
                    breathingProtocolListCard
                }
            }
        }
    }

    private var breathingHeroCard: some View {
        ScholarCard(accentBorder: themeAccent.opacity(0.38), padding: 20) {
            VStack(spacing: 16) {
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
                        tint: breath.sessionFinished ? ChambersEditorialTheme.verified : themeAccent,
                        monospaced: true
                    )
                }

                // Optical Breathing Sphere
                ZStack {
                    Circle()
                        .stroke(ChambersEditorialTheme.hairline, lineWidth: 7)

                    Circle()
                        .trim(from: 0, to: CGFloat(breath.overallProgress))
                        .stroke(
                            breath.sessionFinished ? ChambersEditorialTheme.verified : themeAccent,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: breath.overallProgress)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    themeAccent.opacity(0.42),
                                    themeAccent.opacity(0.14),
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

                    VStack(spacing: 5) {
                        Text(breath.sessionFinished ? "Reset Complete" : (breath.isRunning ? breath.currentPhase.kind.label : "Ready to Begin"))
                            .font(ScholarType.cardHeading)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                        Text(breath.sessionFinished ? "✓" : "\(breath.phaseSecondsRemaining)s")
                            .font(.system(size: 38, weight: .light, design: .monospaced))
                            .foregroundStyle(themeAccent)
                    }
                }
                .frame(width: 210, height: 210)

                Text(breath.sessionFinished
                     ? "Take a quiet beat before returning to your reading or drill."
                     : breath.currentPhase.kind.cue)
                    .font(ScholarType.subhead)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 400)

                ScrollView(.horizontal, showsIndicators: false) {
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
                                    Capsule().fill(isActive ? themeAccent : ChambersEditorialTheme.paperSubtle)
                                )
                        }
                    }
                }

                ChambersGlassContainer(spacing: 12) {
                    HStack(spacing: 12) {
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
                            .chambersGlassAction(prominent: true, tint: themeAccent)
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
                                .chambersGlassAction()
                        }
                        .buttonStyle(.plain)
                    }
                }

                Stepper(value: $breath.totalRounds, in: 3...10) {
                    Text("Length: \(breath.totalRounds) rounds")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }
                .frame(maxWidth: 260)
                .disabled(breath.isRunning)

                if breath.completedCyclesCount > 0 {
                    ScholarPill(
                        text: "\(breath.completedCyclesCount) session\(breath.completedCyclesCount == 1 ? "" : "s") completed",
                        tint: ChambersEditorialTheme.verified,
                        monospaced: true
                    )
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var breathingProtocolListCard: some View {
        ScholarCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                ScholarEyebrow(text: "Choose a Rhythm")
                Text("Select what fits this moment:")
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                ForEach(ZenBreathingStrategy.allCases) { strategy in
                    let isSelected = breath.strategy == strategy
                    Button {
                        breath.selectStrategy(strategy)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Image(systemName: strategy.systemImage)
                                    .font(.subheadline)
                                    .foregroundStyle(isSelected ? themeAccent : ChambersEditorialTheme.inkSecondary)
                                Text(strategy.rawValue)
                                    .font(ScholarType.cardHeading)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                Spacer()
                                Text(strategy.cadenceBadge)
                                    .font(ScholarType.monoBold)
                                    .foregroundStyle(isSelected ? themeAccent : ChambersEditorialTheme.inkTertiary)
                            }
                            Text(strategy.rationale)
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                .multilineTextAlignment(.leading)
                                .lineSpacing(2)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSelected ? themeAccent.opacity(0.14) : ChambersEditorialTheme.notesCanvasFill)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? themeAccent.opacity(0.55) : ChambersEditorialTheme.notesCanvasBorder,
                                            lineWidth: isSelected ? 1.1 : 0.75
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Inviting Focus Studio (Timer Ring Left + Instructions & Micro-Step Right — Zero Hidden Steps)

    private var focusTimerSection: some View {
        let isWide: Bool = {
            #if os(iOS)
            return sizeClass == .regular
            #else
            return true
            #endif
        }()

        return Group {
            if isWide {
                HStack(alignment: .top, spacing: 18) {
                    focusTimerHeroCard
                        .frame(maxWidth: .infinity)
                    focusInvitationGuideColumn
                        .frame(width: 400)
                }
            } else {
                VStack(spacing: 16) {
                    focusInvitationGuideColumn
                    focusTimerHeroCard
                }
            }
        }
    }

    private var focusTimerHeroCard: some View {
        ScholarCard(accentBorder: themeAccent.opacity(0.35), padding: 20) {
            VStack(spacing: 18) {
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
                                        Capsule().fill(isSelected ? themeAccent : ChambersEditorialTheme.paperSubtle)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text(timer.preset.friendlyNote)
                    .font(ScholarType.caption)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .multilineTextAlignment(.center)

                // Luminous Focus Ring
                ZStack {
                    Circle()
                        .stroke(ChambersEditorialTheme.hairline, lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: CGFloat(max(0.0, min(1.0, timer.progress))))
                        .stroke(
                            themeAccent,
                            style: StrokeStyle(lineWidth: 9, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.4), value: timer.progress)

                    VStack(spacing: 6) {
                        Text(timer.formattedTime)
                            .font(.system(size: 46, weight: .light, design: .monospaced))
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        Text(timer.isRunning ? "Holding Time for You" : "Ready When You Are")
                            .font(ScholarType.caption)
                            .foregroundStyle(themeAccent)
                    }
                }
                .frame(width: 214, height: 214)

                if !timer.sessionIntention.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Right now: \(timer.sessionIntention)")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }

                ChambersGlassContainer(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            timer.toggleStartPause()
                        } label: {
                            Label(
                                timer.isRunning ? "Pause" : "Begin Block",
                                systemImage: timer.isRunning ? "pause.fill" : "play.fill"
                            )
                            .font(ScholarType.bodyMedium)
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 22)
                            .padding(.vertical, 10)
                            .chambersGlassAction(prominent: true, tint: themeAccent)
                        }
                        .buttonStyle(.plain)

                        if timer.isRunning {
                            Button {
                                timer.recordGentleRefocus()
                            } label: {
                                Label("Refocus Gently", systemImage: "arrow.uturn.left")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .chambersGlassAction()
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                timer.stoppedAtDraft = timer.sessionIntention
                                timer.showLoopClosureCard = true
                            } label: {
                                Label("Close the Loop", systemImage: "checkmark.circle")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .chambersGlassAction()
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            timer.reset()
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                                .font(ScholarType.bodyMedium)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .padding(10)
                                .chambersGlassAction()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Reset Timer")
                    }
                }

                if timer.completedSessions > 0 || timer.refocusCount > 0 {
                    HStack(spacing: 8) {
                        if timer.completedSessions > 0 {
                            ScholarPill(
                                text: "\(timer.completedSessions) block\(timer.completedSessions == 1 ? "" : "s") completed",
                                tint: ChambersEditorialTheme.verified,
                                monospaced: true
                            )
                        }
                        if timer.refocusCount > 0 {
                            ScholarPill(
                                text: "\(timer.refocusCount) gentle refocus",
                                tint: themeAccent,
                                monospaced: true
                            )
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var focusInvitationGuideColumn: some View {
        VStack(spacing: 14) {
            if let carryOver = timer.latestNextStep, timer.sessionIntention.isEmpty {
                ScholarCard(accentBorder: themeAccent.opacity(0.45), padding: 14) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            ScholarEyebrow(text: "Pick Up Where You Left Off")
                            Text(carryOver)
                                .font(ScholarType.subhead)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                        Spacer()
                        Button("Use This Step") {
                            timer.sessionIntention = carryOver
                            if timer.preset != .microStart {
                                timer.selectPreset(.microStart)
                            }
                        }
                        .font(ScholarType.caption.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .chambersGlassAction(prominent: true, tint: themeAccent)
                    }
                }
            }

            ScholarCard(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    ScholarEyebrow(text: "How To Use This Block")
                    VStack(alignment: .leading, spacing: 6) {
                        guideStepRow("1", "Pick just one small physical action—not the whole reading.")
                        guideStepRow("2", "Tap Begin Block and let the ring carry the sense of time.")
                        guideStepRow("3", "When finished, tap Close the Loop so your mind can fully release it.")
                    }

                    TextField("Smallest first step (e.g., Read p. 1 and underline the issue)", text: $timer.sessionIntention, axis: .vertical)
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
                                        .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 0.75)
                                )
                        )

                    Text("If attention drifts: \(timer.driftPlan)")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            driftPlanChip("1 Sigh + Return") { "Take 1 Physiological Sigh, look back at my small first step, and continue." }
                            driftPlanChip("Shrink to 2 Min") { "Shrink the task to one 2-minute physical action and restart." }
                            driftPlanChip("Park Distraction") { "Jot the interrupting thought into Close the Loop and stay on the page." }
                        }
                    }
                }
            }

            if timer.showLoopClosureCard {
                ScholarCard(accentBorder: themeAccent.opacity(0.6), padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        ScholarEyebrow(text: "Close the Loop · Working-Memory Offload")
                        Text("Note where you stopped and your first 2-minute step for next time so nothing weighs on working memory.")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                        TextField("Where I stopped (e.g., Finished Facts on p. 3)", text: $timer.stoppedAtDraft)
                            .font(ScholarType.body)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                        TextField("First step for next session (e.g., Pin Rule quote on p. 4)", text: $timer.nextMicroStepDraft)
                            .font(ScholarType.body)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                        TextField("Thought parking lot (unrelated reminder to release now, optional)", text: $timer.parkedThoughtDraft)
                            .font(ScholarType.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(ChambersEditorialTheme.notesCanvasFill))

                        HStack {
                            Button("Skip") { timer.showLoopClosureCard = false }
                                .font(ScholarType.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            Spacer()
                            Button("Save & Close Loop") {
                                timer.saveLoopClosure()
                            }
                            .font(ScholarType.caption.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .chambersGlassAction(prominent: true, tint: ChambersEditorialTheme.verified)
                        }
                    }
                }
            }

            if !timer.closedLoops.isEmpty {
                ScholarCard(padding: 14) {
                    DisclosureGroup("Saved Closed Loops (\(timer.closedLoops.count))") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(timer.closedLoops.prefix(5)) { loop in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(loop.stoppedAt.isEmpty ? "Completed focus block" : loop.stoppedAt)
                                        .font(ScholarType.subhead)
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    if !loop.nextMicroStep.isEmpty {
                                        Text("Next: \(loop.nextMicroStep)")
                                            .font(ScholarType.caption)
                                            .foregroundStyle(themeAccent)
                                    }
                                    if !loop.parkedThought.isEmpty {
                                        Text("Parked: \(loop.parkedThought)")
                                            .font(ScholarType.caption)
                                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .font(ScholarType.caption.weight(.semibold))
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .tint(themeAccent)
                }
            }
        }
    }

    @ViewBuilder
    private func guideStepRow(_ number: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(ScholarType.monoBold)
                .foregroundStyle(themeAccent)
                .frame(width: 18, height: 18)
                .background(Circle().fill(themeAccent.opacity(0.15)))
            Text(text)
                .font(ScholarType.caption)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                .lineSpacing(2)
        }
    }

    @ViewBuilder
    private func driftPlanChip(_ label: String, plan: @escaping () -> String) -> some View {
        Button {
            timer.driftPlan = plan()
        } label: {
            Text(label)
                .font(ScholarType.caption)
                .foregroundStyle(themeAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .chambersGlassAction(tint: themeAccent)
        }
        .buttonStyle(.plain)
    }
}
#endif
