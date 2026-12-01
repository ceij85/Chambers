import SwiftUI
#if canImport(PencilKit) && os(iOS)
import PencilKit
#endif

// MARK: - Guided Case Briefing Split Workspace (Build 5 — Clean Surface, Larger Reader & Pop-Out Notepad)
// - Single unified navigation driven by parent room (zero duplicate navigation bars)
// - Translucent workspace surface lets Cobalt Skyline / Twilight Dusk / Emerald / Archival Paper shine through
// - Zero mid-word wrapping even on narrow split widths
// - 1-tap "Expand Opinion" for full-width reading + 1-tap "Pop Out" full-screen Typed / Apple Pencil Notepad

private final class GuidedWorkspaceUIState: ObservableObject {
    @Published var pendingSelection: PendingPDFSelection?
    @Published var selectedSpeakerRole: SourceSpeakerRole = .majority
    @Published var focusedAnchor: SourceAnchor?
    @Published var pageJumpRequest: PDFPageJumpRequest?
    @Published var currentPDFPage: Int = 0
    @Published var swapPanesForLeftHand: Bool = false
    @Published var isOpinionExpanded: Bool = false
    @Published var showScratchpad: Bool = false
    @Published var showPopOutNotepad: Bool = false
    @Published var popOutMode: PopOutNotepadMode = .pencil
    @Published var popOutTarget: PopOutNotepadTarget = .activeStep
    @Published var compactPane: GuidedBriefWorkspaceView.CompactPane = .notes
    @Published var peekHoldingInTeach: Bool = false
    @Published var isToolPickerVisible: Bool = true
}

enum PopOutNotepadMode: String, CaseIterable {
    case notes = "Typed Notes"
    case pencil = "Apple Pencil Pad"
}

enum PopOutNotepadTarget {
    case activeStep
    case teachExplanation
}

public struct GuidedBriefWorkspaceView: View {
    @Binding public var brief: GuidedCaseBrief
    public let pdfURL: URL
    public let activeRoom: GuidedWorkspaceRoom
    public let isSterlingAvailable: Bool
    public let isBreakingDown: Bool
    public let sterlingStatusMessage: String?
    public let sterlingErrorMessage: String?
    public let isVoiceAvailable: Bool
    public let isVoiceActive: Bool
    public let onAskSterlingBreakdown: (() -> Void)?
    public let onSpeakText: ((String) -> Void)?
    public let onStopVoice: (() -> Void)?
    public let onStartSocraticCrossExam: (() -> Void)?
    public let onSelectRoom: ((GuidedWorkspaceRoom) -> Void)?
    public let onPersist: (GuidedCaseBrief) -> Void

    @StateObject private var ui = GuidedWorkspaceUIState()

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    public enum GuidedWorkspaceRoom: String, CaseIterable, Identifiable {
        case brief = "Brief"
        case teach = "Own Words"
        case challenge = "Socratic Drill"
        public var id: String { rawValue }
    }

    enum CompactPane: String, CaseIterable {
        case notes = "Notes"
        case pad = "Pad"
        case opinion = "Opinion"
    }

    public init(
        brief: Binding<GuidedCaseBrief>,
        pdfURL: URL,
        activeRoom: GuidedWorkspaceRoom = .brief,
        isSterlingAvailable: Bool = false,
        isBreakingDown: Bool = false,
        sterlingStatusMessage: String? = nil,
        sterlingErrorMessage: String? = nil,
        isVoiceAvailable: Bool = false,
        isVoiceActive: Bool = false,
        onAskSterlingBreakdown: (() -> Void)? = nil,
        onSpeakText: ((String) -> Void)? = nil,
        onStopVoice: (() -> Void)? = nil,
        onStartSocraticCrossExam: (() -> Void)? = nil,
        onSelectRoom: ((GuidedWorkspaceRoom) -> Void)? = nil,
        onPersist: @escaping (GuidedCaseBrief) -> Void
    ) {
        self._brief = brief
        self.pdfURL = pdfURL
        self.activeRoom = activeRoom
        self.isSterlingAvailable = isSterlingAvailable
        self.isBreakingDown = isBreakingDown
        self.sterlingStatusMessage = sterlingStatusMessage
        self.sterlingErrorMessage = sterlingErrorMessage
        self.isVoiceAvailable = isVoiceAvailable
        self.isVoiceActive = isVoiceActive
        self.onAskSterlingBreakdown = onAskSterlingBreakdown
        self.onSpeakText = onSpeakText
        self.onStopVoice = onStopVoice
        self.onStartSocraticCrossExam = onStartSocraticCrossExam
        self.onSelectRoom = onSelectRoom
        self.onPersist = onPersist
    }

    public var body: some View {
        Group {
            #if os(iOS)
            if horizontalSizeClass == .compact {
                compactLayout
            } else {
                splitLayout
            }
            #else
            splitLayout
            #endif
        }
        .background(Color.clear)
        .tint(ChambersEditorialTheme.accent)
        .chambersKeyboardDismissToolbar()
        .onChange(of: ui.showPopOutNotepad) { _, isPresented in
            if isPresented {
                ui.isToolPickerVisible = (ui.popOutMode == .pencil)
            } else {
                ui.isToolPickerVisible = ui.showScratchpad || ui.compactPane == .pad
            }
        }
        .onChange(of: ui.compactPane) { _, newPane in
            ui.isToolPickerVisible = (newPane == .pad)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $ui.showPopOutNotepad) {
            popOutNotepadView
        }
        #else
        .sheet(isPresented: $ui.showPopOutNotepad) {
            popOutNotepadView
                .frame(minWidth: 720, minHeight: 560)
        }
        #endif
    }

    // MARK: - Split Layout (iPad & Mac — Expandable Opinion Reader)

    @ViewBuilder
    private var splitLayout: some View {
        if ui.isOpinionExpanded {
            leftPDFPane
        } else {
            #if os(macOS)
            HSplitView {
                if ui.swapPanesForLeftHand {
                    rightWorkspacePane.frame(minWidth: 360)
                    leftPDFPane.frame(minWidth: 420)
                } else {
                    leftPDFPane.frame(minWidth: 420)
                    rightWorkspacePane.frame(minWidth: 360)
                }
            }
            #else
            HStack(spacing: 0) {
                if ui.swapPanesForLeftHand {
                    rightWorkspacePane
                    Divider().overlay(ChambersEditorialTheme.hairline)
                    leftPDFPane
                } else {
                    leftPDFPane
                    Divider().overlay(ChambersEditorialTheme.hairline)
                    rightWorkspacePane
                }
            }
            #endif
        }
    }

    // MARK: - Compact Layout (iPhone — Notes | Pad | Opinion with clean top clearance)

    private var compactLayout: some View {
        VStack(spacing: 0) {
            Picker("Pane", selection: $ui.compactPane) {
                ForEach(CompactPane.allCases, id: \.self) { pane in
                    Text(pane.rawValue).tag(pane)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 10)

            Divider().overlay(ChambersEditorialTheme.hairline)

            switch ui.compactPane {
            case .opinion:
                leftPDFPane
            case .pad:
                compactScratchpadPane
            case .notes:
                rightWorkspacePane
            }
        }
    }

    private var compactScratchpadPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Scratchpad · \(brief.activeStep.title)")
                        .font(ChambersEditorialTheme.stepHeadingFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Spacer()
                    #if canImport(PencilKit) && os(iOS)
                    Button {
                        ui.isToolPickerVisible.toggle()
                    } label: {
                        Label(
                            ui.isToolPickerVisible ? "Hide Pen Tools" : "Pen Tools",
                            systemImage: ui.isToolPickerVisible ? "pencil.slash" : "pencil.tip.crop.circle"
                        )
                        .font(ChambersEditorialTheme.captionFont)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.bordered)
                    #endif
                    Button {
                        ui.popOutTarget = .activeStep
                        ui.popOutMode = .pencil
                        ui.isToolPickerVisible = true
                        ui.showPopOutNotepad = true
                    } label: {
                        Label("Full Screen", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(ChambersEditorialTheme.captionFont)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.bordered)
                }
                #if canImport(PencilKit) && os(iOS)
                PencilScratchpadCanvas(
                    drawingData: Binding(
                        get: { brief.entries[brief.activeStep]?.pencilDrawingData },
                        set: {
                            brief.setPencilDrawingData($0, for: brief.activeStep)
                            onPersist(brief)
                        }
                    ),
                    isToolPickerVisible: $ui.isToolPickerVisible
                )
                .frame(minHeight: 380)
                .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                )
                #else
                Text("Apple Pencil scratchpad is available on iPad and iPhone.")
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                #endif
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .chambersInteractiveScroll()
        .background(ChambersEditorialTheme.workspaceScrim)
    }

    // MARK: - Left Pane: Read-Only Judicial Opinion PDF (With Larger Reading Area Toggle)

    private var leftPDFPane: some View {
        VStack(spacing: 0) {
            if let origin = brief.document.sourceOrigin, !origin.isEmpty, origin != "Local PDF" {
                HStack(spacing: 8) {
                    Image(systemName: "building.columns")
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    let metaParts = [brief.document.citation, brief.document.courtName, brief.document.decisionDate]
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    Text(metaParts.isEmpty ? origin : metaParts.joined(separator: " · "))
                        .font(ChambersEditorialTheme.captionFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineLimit(1)
                    Spacer()
                    if let urlString = brief.document.sourceURL, let url = URL(string: urlString) {
                        Link("Source", destination: url)
                            .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                            .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(ChambersEditorialTheme.paperSubtle)
            }

            if !brief.document.hasSelectableTextLayer {
                HStack(spacing: 8) {
                    Image(systemName: "doc.viewfinder")
                        .foregroundStyle(ChambersEditorialTheme.caution)
                    Text("Scanned PDF detected — text selection unavailable. You can still brief manually and record page numbers.")
                        .font(ChambersEditorialTheme.captionFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(ChambersEditorialTheme.paperSubtle)
            }

            #if canImport(PDFKit)
            ReadOnlyPDFReaderView(
                pdfURL: pdfURL,
                anchors: brief.anchors,
                focusedAnchor: ui.focusedAnchor,
                pageJumpRequest: ui.pageJumpRequest,
                onSelectionChanged: { selection in
                    ui.pendingSelection = selection
                },
                onPageChanged: { page in
                    ui.currentPDFPage = page
                }
            )
            #else
            ContentUnavailableView("PDF Viewer Unavailable", systemImage: "doc.text")
            #endif

            if let selection = ui.pendingSelection {
                pinQuoteBar(for: selection)
            } else {
                HStack(spacing: 10) {
                    Text(brief.document.title)
                        .font(ChambersEditorialTheme.captionFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineLimit(1)

                    Spacer()

                    Text("Page \(ui.currentPDFPage + 1) of \(max(brief.document.pageCount, 1))")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    #if os(iOS)
                    if horizontalSizeClass != .compact {
                        pdfReaderControls
                    }
                    #else
                    pdfReaderControls
                    #endif
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(ChambersEditorialTheme.paperElevated)
            }
        }
    }

    private var pdfReaderControls: some View {
        HStack(spacing: 8) {
            Button {
                ui.swapPanesForLeftHand.toggle()
            } label: {
                Image(systemName: ui.swapPanesForLeftHand
                      ? "rectangle.lefthalf.inset.filled"
                      : "rectangle.righthalf.inset.filled")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .help("Swap opinion and writing panes")

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    ui.isOpinionExpanded.toggle()
                }
            } label: {
                Label(
                    ui.isOpinionExpanded ? "Split View" : "Expand Reader",
                    systemImage: ui.isOpinionExpanded
                        ? "arrow.down.right.and.arrow.up.left"
                        : "arrow.up.left.and.arrow.down.right"
                )
                .font(ChambersEditorialTheme.captionFont)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.bordered)
        }
    }

    private func pinQuoteBar(for selection: PendingPDFSelection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("“\(selection.quotedText)”")
                    .font(ChambersEditorialTheme.quoteFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(2)
                Spacer()
            }
            HStack(spacing: 10) {
                Picker("Speaker", selection: $ui.selectedSpeakerRole) {
                    ForEach(SourceSpeakerRole.allCases) { role in
                        Text(role.rawValue).tag(role)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()

                Spacer()

                Button {
                    let anchor = SourceAnchor(
                        step: brief.activeStep,
                        quotedText: selection.quotedText,
                        pageIndex: selection.pageIndex,
                        speakerRole: ui.selectedSpeakerRole,
                        lineRects: selection.lineRects
                    )
                    brief.addAnchor(anchor)
                    ui.focusedAnchor = anchor
                    ui.pendingSelection = nil
                    onPersist(brief)
                } label: {
                    Label("Pin to \(brief.activeStep.title)", systemImage: "bookmark")
                        .lineLimit(1)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(ChambersEditorialTheme.paperElevated)
        .overlay(alignment: .top) {
            Divider().overlay(ChambersEditorialTheme.hairline)
        }
    }

    // MARK: - Right Pane: Translucent Editorial Workspace (Single Unified Room)

    private var rightWorkspacePane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                caseHeader

                switch activeRoom {
                case .brief:
                    sterlingBridgePanel
                    guidedBriefStepView
                case .teach:
                    teachRoomView
                case .challenge:
                    challengeRoomView
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
        .background(ChambersEditorialTheme.workspaceScrim)
    }

    // Clean two-row header: zero mid-word vertical wrapping even when sidebar is open
    private var caseHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(brief.document.title)
                .font(ChambersEditorialTheme.caseTitleFont)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .lineLimit(2)

            TextField("Subject (e.g., Torts, Constitutional Law)", text: Binding(
                get: { brief.document.subjectTag },
                set: {
                    brief.document.subjectTag = $0
                    brief.updatedAt = Date()
                    onPersist(brief)
                }
            ))
            .textFieldStyle(.plain)
            .font(ChambersEditorialTheme.captionFont)
            .foregroundStyle(ChambersEditorialTheme.inkSecondary)

            HStack(spacing: 10) {
                Picker("Policy", selection: Binding(
                    get: { brief.resolvedPolicyMode },
                    set: {
                        brief.policyMode = $0.rawValue
                        brief.updatedAt = Date()
                        onPersist(brief)
                    }
                )) {
                    ForEach(CoursePolicyMode.allCases) { mode in
                        Text(mode.shortLabel).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .font(ChambersEditorialTheme.pinMonoFont)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 8)

                Text("\(brief.completedRequiredStepCount)/\(brief.totalRequiredStepCount) steps")
                    .font(ChambersEditorialTheme.pinMonoFont)
                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Divider()
                .overlay(ChambersEditorialTheme.hairline)
                .padding(.top, 2)
        }
    }

    // MARK: - Sterling Bridge Panel (On-the-Fly PDF Breakdown + Verified Chunks + Human Review)

    private var sterlingBridgePanel: some View {
        let isLockedByPolicy = brief.resolvedPolicyMode == .strictNoAI
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Earl Grey Analysis")
                        .font(ChambersEditorialTheme.proseMediumFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(1)
                    Text(
                        isLockedByPolicy
                            ? "Locked under Strict No AI — offline briefing & PDF quoting remain active."
                            : (isSterlingAvailable
                                ? "Break down this opinion on the fly from page-indexed sections."
                                : "Connect your AI server in Settings to run Earl Grey on this PDF.")
                    )
                    .font(ChambersEditorialTheme.captionFont)
                    .foregroundStyle(isLockedByPolicy ? ChambersEditorialTheme.caution : ChambersEditorialTheme.inkSecondary)
                }

                Spacer(minLength: 8)

                if let onAskSterlingBreakdown {
                    Button {
                        onAskSterlingBreakdown()
                    } label: {
                        HStack(spacing: 6) {
                            if isBreakingDown {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: isLockedByPolicy ? "lock.shield.fill" : "text.magnifyingglass")
                            }
                            Text(isBreakingDown ? "Reading..." : (brief.sterlingBreakdown == nil ? "Analyze Case" : "Refresh"))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .font(ChambersEditorialTheme.captionFont)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isBreakingDown || isLockedByPolicy || !isSterlingAvailable)
                }
            }

            if let status = sterlingStatusMessage, !status.isEmpty {
                Text(status)
                    .font(ChambersEditorialTheme.captionFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }

            if let error = sterlingErrorMessage, !error.isEmpty {
                Text(error)
                    .font(ChambersEditorialTheme.captionFont)
                    .foregroundStyle(ChambersEditorialTheme.caution)
            }

            if let breakdown = brief.sterlingBreakdown {
                sterlingBreakdownDetail(breakdown)
            }
        }
        .padding(14)
        .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isLockedByPolicy ? ChambersEditorialTheme.caution.opacity(0.45) : ChambersEditorialTheme.notesCanvasBorder,
                    lineWidth: 1
                )
        )
    }

    private func sterlingBreakdownDetail(_ breakdown: SterlingBreakdownResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("\(breakdown.verifiedChunkCount)/\(breakdown.citedChunks.count) verified")
                    .font(ChambersEditorialTheme.pinMonoFont)
                    .foregroundStyle(ChambersEditorialTheme.verified)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if !breakdown.humanReviewFlags.isEmpty {
                    Text("· \(breakdown.humanReviewFlags.count) review")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.caution)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Spacer()
                if isVoiceActive, let onStopVoice {
                    Button {
                        onStopVoice()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .font(ChambersEditorialTheme.captionFont)
                    .buttonStyle(.bordered)
                } else if isVoiceAvailable, brief.resolvedPolicyMode != .strictNoAI, let onSpeakText, !breakdown.overview.isEmpty {
                    Button {
                        onSpeakText(breakdown.overview)
                    } label: {
                        Label("Listen", systemImage: "speaker.wave.2.fill")
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .font(ChambersEditorialTheme.captionFont)
                    .buttonStyle(.bordered)
                }
                Button("Fill Steps") {
                    applySterlingDraftToEmptySteps(breakdown)
                }
                .font(ChambersEditorialTheme.captionFont)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .buttonStyle(.bordered)
            }

            if !breakdown.overview.isEmpty {
                Text(breakdown.overview)
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineSpacing(3)
            }

            if let points = breakdown.speakingPoints, !points.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Speak Knowledgeably in Class")
                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    ForEach(points, id: \.self) { point in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(ChambersEditorialTheme.promptFont)
                                .foregroundStyle(ChambersEditorialTheme.accent)
                            Text(point)
                                .font(ChambersEditorialTheme.promptFont)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .lineSpacing(2)
                        }
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ChambersEditorialTheme.paperSubtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if let counters = breakdown.counterarguments, !counters.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Counterarguments & Analytical Tension")
                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    ForEach(counters, id: \.self) { counter in
                        HStack(alignment: .top, spacing: 6) {
                            Text("•")
                                .font(ChambersEditorialTheme.captionFont)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            Text(counter)
                                .font(ChambersEditorialTheme.captionFont)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                .lineSpacing(2)
                        }
                    }
                }
            }

            if !breakdown.citedChunks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Verified Source Chunks (Tap to Jump)")
                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                    ForEach(breakdown.citedChunks) { chunk in
                        Button {
                            jumpToPDFPage(pageIndex: chunk.jumpPageIndex, highlightQuery: chunk.quote)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text("p. \(chunk.jumpPageNumber)")
                                        .font(ChambersEditorialTheme.pinMonoFont)
                                        .foregroundStyle(ChambersEditorialTheme.accent)
                                        .fixedSize(horizontal: true, vertical: false)
                                    Text(chunk.step.shortLabel)
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                        .lineLimit(1)
                                    Text("· \(chunk.speakerRole.rawValue)")
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(chunk.verificationStatus.label)
                                        .font(ChambersEditorialTheme.pinMonoFont)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .foregroundStyle(
                                            chunk.verificationStatus == .verified && !chunk.needsHumanReview
                                                ? ChambersEditorialTheme.verified
                                                : ChambersEditorialTheme.caution
                                        )
                                }
                                Text("“\(chunk.quote)”")
                                    .font(ChambersEditorialTheme.quoteFont)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .multilineTextAlignment(.leading)
                                if let reason = chunk.humanReviewReason {
                                    Text("Review: \(reason)")
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.caution)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(ChambersEditorialTheme.paperSubtle, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !breakdown.humanReviewFlags.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Needs Human Review")
                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                        .foregroundStyle(ChambersEditorialTheme.caution)

                    ForEach(breakdown.humanReviewFlags) { flag in
                        Button {
                            if let page = flag.pageNumber {
                                jumpToPDFPage(pageIndex: max(0, page - 1), highlightQuery: flag.excerpt.isEmpty ? nil : flag.excerpt)
                            }
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.caption)
                                    .foregroundStyle(ChambersEditorialTheme.caution)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(flag.pageNumber != nil ? "\(flag.area) · p. \(flag.pageNumber!)" : flag.area)
                                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    Text(flag.reason)
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer()
                            }
                            .padding(8)
                            .background(ChambersEditorialTheme.caution.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func applySterlingDraftToEmptySteps(_ breakdown: SterlingBreakdownResult) {
        for (step, text) in breakdown.steps {
            let existing = brief.text(for: step).trimmingCharacters(in: .whitespacesAndNewlines)
            if existing.isEmpty && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                brief.setText(text, for: step)
            }
        }
        onPersist(brief)
    }

    private func jumpToPDFPage(pageIndex: Int, highlightQuery: String?) {
        ui.pageJumpRequest = PDFPageJumpRequest(pageIndex: pageIndex, highlightQuery: highlightQuery)
        #if os(iOS)
        if horizontalSizeClass == .compact {
            ui.compactPane = .opinion
        }
        #endif
    }

    // MARK: - Guided Brief (One Step at a Time + Pop-Out Full-Screen Notepad)

    private var guidedBriefStepView: some View {
        VStack(alignment: .leading, spacing: 16) {
            stepProgressRail

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(brief.activeStep.title)
                        .font(ChambersEditorialTheme.stepHeadingFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    if brief.activeStep.isOptionalForCompletion {
                        Text("Optional")
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Spacer()
                    Text("\(brief.activeStep.index + 1) / \(GuidedBriefStep.allCases.count)")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(brief.activeStep.guidingPrompt)
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .lineSpacing(3)
            }

            // Writing Surface Header with Pop-Out Full-Screen Notepad button
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Notes")
                        .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    Spacer()
                    Button {
                        ui.popOutTarget = .activeStep
                        ui.popOutMode = .notes
                        ui.showPopOutNotepad = true
                    } label: {
                        Label("Pop Out", systemImage: "arrow.up.left.and.arrow.down.right")
                            .font(ChambersEditorialTheme.captionFont)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.bordered)

                    #if canImport(PencilKit) && os(iOS)
                    Button {
                        ui.popOutTarget = .activeStep
                        ui.popOutMode = .pencil
                        ui.showPopOutNotepad = true
                    } label: {
                        Label("Pencil Pad", systemImage: "pencil.tip.crop.circle")
                            .font(ChambersEditorialTheme.captionFont)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(.bordered)
                    #endif
                }

                TextEditor(text: Binding(
                    get: { brief.text(for: brief.activeStep) },
                    set: {
                        brief.setText($0, for: brief.activeStep)
                        onPersist(brief)
                    }
                ))
                .font(ChambersEditorialTheme.proseFont)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 165)
                .padding(12)
                .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                )
            }

            pinnedAnchorsSection(for: brief.activeStep)

            #if canImport(PencilKit) && os(iOS)
            if horizontalSizeClass != .compact {
                DisclosureGroup("Inline Pencil Scratchpad", isExpanded: $ui.showScratchpad) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Spacer()
                            Button {
                                ui.isToolPickerVisible.toggle()
                            } label: {
                                Label(
                                    ui.isToolPickerVisible ? "Hide Pen Tools" : "Show Pen Tools",
                                    systemImage: ui.isToolPickerVisible ? "pencil.slash" : "pencil.tip.crop.circle"
                                )
                                .font(ChambersEditorialTheme.captionFont)
                            }
                            .buttonStyle(.bordered)
                        }

                        PencilScratchpadCanvas(
                            drawingData: Binding(
                                get: { brief.entries[brief.activeStep]?.pencilDrawingData },
                                set: {
                                    brief.setPencilDrawingData($0, for: brief.activeStep)
                                    onPersist(brief)
                                }
                            ),
                            isToolPickerVisible: $ui.isToolPickerVisible
                        )
                        .frame(height: 240)
                        .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                        )
                        Text("Draw with Apple Pencil or touch. Sketches save automatically to \(brief.activeStep.title) without altering your original read-only PDF. Tap Pencil Pad above for full-screen writing.")
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    }
                    .padding(.top, 8)
                }
                .onChange(of: ui.showScratchpad) { _, expanded in
                    ui.isToolPickerVisible = expanded
                }
                .font(ChambersEditorialTheme.promptFont)
                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }
            #endif

            Divider().overlay(ChambersEditorialTheme.hairline)

            stepNavigationFooter
        }
    }

    private var stepProgressRail: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(GuidedBriefStep.allCases) { step in
                    let isSelected = step == brief.activeStep
                    let isDone = brief.entries[step]?.hasContent == true
                    Button {
                        brief.activeStep = step
                    } label: {
                        HStack(spacing: 5) {
                            if isDone {
                                Image(systemName: "checkmark")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(ChambersEditorialTheme.verified)
                            }
                            Text(step.shortLabel)
                                .font(ChambersEditorialTheme.captionFont.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(
                                    isSelected
                                        ? ChambersEditorialTheme.inkPrimary
                                        : ChambersEditorialTheme.inkSecondary
                                )
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .frame(minHeight: 36)
                        .background(
                            isSelected ? ChambersEditorialTheme.paperSubtle : Color.clear,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(step.title), \(isDone ? "completed" : "not yet completed")")
                }
            }
        }
    }

    @ViewBuilder
    private func pinnedAnchorsSection(for step: GuidedBriefStep) -> some View {
        let stepAnchors = brief.anchors(for: step)
        VStack(alignment: .leading, spacing: 10) {
            Text("Pinned Passages")
                .font(ChambersEditorialTheme.captionFont.weight(.medium))
                .foregroundStyle(ChambersEditorialTheme.inkTertiary)

            if stepAnchors.isEmpty {
                Text("Highlight text in the opinion to pin a verbatim citation to \(step.title).")
                    .font(ChambersEditorialTheme.captionFont)
                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
            } else {
                ForEach(stepAnchors) { anchor in
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle()
                            .fill(ChambersEditorialTheme.accent)
                            .frame(width: 2)

                        Button {
                            ui.focusedAnchor = anchor
                            #if os(iOS)
                            if horizontalSizeClass == .compact {
                                ui.compactPane = .opinion
                            }
                            #endif
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 8) {
                                    Text(anchor.citationChipLabel)
                                        .font(ChambersEditorialTheme.pinMonoFont)
                                        .foregroundStyle(ChambersEditorialTheme.accent)
                                    Text(anchor.speakerRole.rawValue)
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                }
                                Text("“\(anchor.quotedText)”")
                                    .font(ChambersEditorialTheme.quoteFont)
                                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button(role: .destructive) {
                            brief.removeAnchor(id: anchor.id)
                            if ui.focusedAnchor?.id == anchor.id { ui.focusedAnchor = nil }
                            onPersist(brief)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption)
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                .frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove pinned quote")
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var stepNavigationFooter: some View {
        let all = GuidedBriefStep.allCases
        let idx = brief.activeStep.index
        return HStack {
            Button {
                if idx > 0 { brief.activeStep = all[idx - 1] }
            } label: {
                Label("Previous", systemImage: "chevron.left")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.bordered)
            .disabled(idx == 0)

            Spacer()

            if idx < all.count - 1 {
                Button {
                    brief.activeStep = all[idx + 1]
                } label: {
                    Label("Next: \(all[idx + 1].shortLabel)", systemImage: "chevron.right")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    onSelectRoom?(.teach)
                } label: {
                    Label("Continue to Own Words", systemImage: "book.pages")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - Own Words Room (Student Synthesis + Pop-Out Full-Screen Notepad)

    private var teachRoomView: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your Synthesis (In Your Own Words)")
                        .font(ChambersEditorialTheme.stepHeadingFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("Without copying from the opinion, explain in your own words how the court moved from the facts and rule to its holding.")
                        .font(ChambersEditorialTheme.promptFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                }
                Spacer(minLength: 8)
                Button {
                    ui.popOutTarget = .teachExplanation
                    ui.popOutMode = .notes
                    ui.showPopOutNotepad = true
                } label: {
                    Label("Pop Out", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(ChambersEditorialTheme.captionFont)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.bordered)
            }

            TextEditor(text: Binding(
                get: { brief.teachExplanation },
                set: {
                    brief.teachExplanation = $0
                    brief.updatedAt = Date()
                    onPersist(brief)
                }
            ))
            .font(ChambersEditorialTheme.proseFont)
            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
            .scrollContentBackground(.hidden)
            .frame(minHeight: 200)
            .padding(12)
            .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
            )

            DisclosureGroup("Peek at My Holding & Pinned Quotes", isExpanded: $ui.peekHoldingInTeach) {
                VStack(alignment: .leading, spacing: 10) {
                    let holding = brief.text(for: .holding).trimmingCharacters(in: .whitespacesAndNewlines)
                    Text(holding.isEmpty ? "No holding drafted yet." : holding)
                        .font(ChambersEditorialTheme.proseFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)

                    ForEach(brief.anchors) { anchor in
                        Button {
                            ui.focusedAnchor = anchor
                            #if os(iOS)
                            if horizontalSizeClass == .compact { ui.compactPane = .opinion }
                            #endif
                        } label: {
                            Text("\(anchor.citationChipLabel): “\(anchor.quotedText)”")
                                .font(ChambersEditorialTheme.quoteFont)
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            }
            .font(ChambersEditorialTheme.promptFont)
            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
        }
    }

    // MARK: - Socratic Drill Room (Sterling's Cross-Examination + Offline Logic Checks)

    private var challengeRoomView: some View {
        let isLockedByPolicy = brief.resolvedPolicyMode == .strictNoAI
        return VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Earl Grey's Socratic Cross-Examination")
                    .font(ChambersEditorialTheme.stepHeadingFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                Text("Earl Grey challenges your legal reasoning and logic—testing whether your facts satisfy every element of the rule and whether your holding holds up under pressure.")
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
            }

            if let onStartSocraticCrossExam {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Live Socratic Cold-Call with Earl Grey")
                                .font(ChambersEditorialTheme.proseMediumFont)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            Text(
                                isLockedByPolicy
                                    ? "Paused under Strict No AI — offline reasoning checks below remain active."
                                    : (isSterlingAvailable
                                        ? "Earl Grey uses your current brief and analysis to cross-examine your logic—no need to re-read the PDF."
                                        : "Connect your AI server in Settings to run live Socratic cross-examination.")
                            )
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(isLockedByPolicy ? ChambersEditorialTheme.caution : ChambersEditorialTheme.inkSecondary)
                        }
                        Spacer(minLength: 8)
                        Button {
                            onStartSocraticCrossExam()
                        } label: {
                            Label("Cross-Examine Me", systemImage: isLockedByPolicy ? "lock.shield.fill" : "scale.3d")
                                .font(ChambersEditorialTheme.captionFont)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isLockedByPolicy || !isSterlingAvailable)
                    }
                }
                .padding(14)
                .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isLockedByPolicy ? ChambersEditorialTheme.caution.opacity(0.45) : ChambersEditorialTheme.accent.opacity(0.45),
                            lineWidth: 1
                        )
                )
            }

            ForEach($brief.selfChecks) { $item in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Toggle(isOn: $item.isChecked) {
                            Text(item.category)
                                .font(ChambersEditorialTheme.proseMediumFont)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        }
                        .onChange(of: item.isChecked) { _, _ in onPersist(brief) }

                        Button("Jump to \(item.linkedStep.shortLabel)") {
                            brief.activeStep = item.linkedStep
                            onSelectRoom?(.brief)
                        }
                        .font(ChambersEditorialTheme.captionFont)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .buttonStyle(.borderless)
                    }

                    Text(item.prompt)
                        .font(ChambersEditorialTheme.promptFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)

                    TextField("Your reasoning check...", text: $item.studentResponse, axis: .vertical)
                        .font(ChambersEditorialTheme.proseFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(2...5)
                        .padding(10)
                        .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                        )
                        .onChange(of: item.studentResponse) { _, _ in onPersist(brief) }

                    HStack(spacing: 8) {
                        Text("Confidence")
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                item.confidenceRating = level
                                onPersist(brief)
                            } label: {
                                Text("\(level)")
                                    .font(ChambersEditorialTheme.pinMonoFont)
                                    .frame(width: 30, height: 30)
                                    .background(
                                        item.confidenceRating == level
                                            ? ChambersEditorialTheme.accent
                                            : ChambersEditorialTheme.paperSubtle,
                                        in: Circle()
                                    )
                                    .foregroundStyle(
                                        item.confidenceRating == level
                                            ? Color.white
                                            : ChambersEditorialTheme.inkSecondary
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Divider().overlay(ChambersEditorialTheme.hairline)
                }
            }
        }
    }

    // MARK: - Pop-Out Full-Screen Writing Studio (Whole-Screen Typed Notes or Apple Pencil Notepad)

    private var popOutNotepadView: some View {
        NavigationStack {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(brief.document.title)
                            .font(ChambersEditorialTheme.caseTitleFont)
                            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            .lineLimit(1)
                        Text(ui.popOutTarget == .activeStep ? brief.activeStep.title : "Your Synthesis (Own Words)")
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                    Spacer()
                    #if canImport(PencilKit) && os(iOS)
                    if ui.popOutTarget == .activeStep {
                        Picker("Mode", selection: $ui.popOutMode) {
                            ForEach(PopOutNotepadMode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 280)
                    }
                    #endif
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                #if canImport(PencilKit) && os(iOS)
                if ui.popOutTarget == .activeStep && ui.popOutMode == .pencil {
                    PencilScratchpadCanvas(
                        drawingData: Binding(
                            get: { brief.entries[brief.activeStep]?.pencilDrawingData },
                            set: {
                                brief.setPencilDrawingData($0, for: brief.activeStep)
                                onPersist(brief)
                            }
                        ),
                        isToolPickerVisible: $ui.isToolPickerVisible
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                } else {
                    popOutTextEditor
                }
                #else
                popOutTextEditor
                #endif
            }
            .background(ChambersEditorialTheme.paperCanvas.ignoresSafeArea())
            .chambersKeyboardDismissToolbar()
            .onChange(of: ui.popOutMode) { _, newMode in
                ui.isToolPickerVisible = (newMode == .pencil)
            }
            .toolbar {
                #if canImport(PencilKit) && os(iOS)
                if ui.popOutTarget == .activeStep && ui.popOutMode == .pencil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            ui.isToolPickerVisible.toggle()
                        } label: {
                            Label(
                                ui.isToolPickerVisible ? "Hide Pen Tools" : "Show Pen Tools",
                                systemImage: ui.isToolPickerVisible ? "pencil.slash" : "pencil.tip.crop.circle"
                            )
                        }
                        .foregroundStyle(ChambersEditorialTheme.accent)
                    }
                }
                #endif
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        ui.isToolPickerVisible = false
                        chambersDismissKeyboard()
                        ui.showPopOutNotepad = false
                    }
                    .font(ChambersEditorialTheme.proseMediumFont)
                    .foregroundStyle(ChambersEditorialTheme.accent)
                }
            }
        }
    }

    private var popOutTextEditor: some View {
        TextEditor(text: Binding(
            get: {
                ui.popOutTarget == .activeStep
                    ? brief.text(for: brief.activeStep)
                    : brief.teachExplanation
            },
            set: { newValue in
                if ui.popOutTarget == .activeStep {
                    brief.setText(newValue, for: brief.activeStep)
                } else {
                    brief.teachExplanation = newValue
                    brief.updatedAt = Date()
                }
                onPersist(brief)
            }
        ))
        .font(ChambersEditorialTheme.proseFont)
        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
        .scrollContentBackground(.hidden)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
        )
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
}

#if canImport(PencilKit) && os(iOS)
private struct PencilScratchpadCanvas: UIViewRepresentable {
    @Binding var drawingData: Data?
    @Binding var isToolPickerVisible: Bool

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .anyInput
        canvas.tool = PKInkingTool(.pen, color: .label, width: 3.0)
        canvas.isUserInteractionEnabled = true
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.delegate = context.coordinator
        if let data = drawingData, let drawing = try? PKDrawing(data: data) {
            canvas.drawing = drawing
        }
        context.coordinator.syncToolPicker(to: canvas, visible: isToolPickerVisible)
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        context.coordinator.parent = self
        if let data = drawingData,
           let incoming = try? PKDrawing(data: data),
           incoming.dataRepresentation() != uiView.drawing.dataRepresentation() {
            uiView.drawing = incoming
        } else if drawingData == nil && !uiView.drawing.strokes.isEmpty {
            uiView.drawing = PKDrawing()
        }
        context.coordinator.syncToolPicker(to: uiView, visible: isToolPickerVisible)
    }

    static func dismantleUIView(_ uiView: PKCanvasView, coordinator: Coordinator) {
        coordinator.detachToolPicker(from: uiView)
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, PKToolPickerObserver {
        var parent: PencilScratchpadCanvas
        private weak var observedCanvas: PKCanvasView?
        private var currentPicker: PKToolPicker?
        private var lastSyncedVisibility: Bool?

        init(parent: PencilScratchpadCanvas) { self.parent = parent }

        private func resolveToolPicker(for canvas: PKCanvasView) -> PKToolPicker {
            if let existing = currentPicker { return existing }
            if let window = canvas.window, let shared = PKToolPicker.shared(for: window) {
                currentPicker = shared
                return shared
            }
            let created = PKToolPicker()
            currentPicker = created
            return created
        }

        func syncToolPicker(to canvas: PKCanvasView, visible: Bool) {
            DispatchQueue.main.async { [weak self, weak canvas] in
                guard let self, let canvas else { return }
                let picker = self.resolveToolPicker(for: canvas)
                if self.observedCanvas !== canvas {
                    picker.addObserver(canvas)
                    picker.addObserver(self)
                    self.observedCanvas = canvas
                }
                if self.lastSyncedVisibility != visible {
                    self.lastSyncedVisibility = visible
                    if visible {
                        picker.setVisible(true, forFirstResponder: canvas)
                        if canvas.window != nil && !canvas.isFirstResponder {
                            canvas.becomeFirstResponder()
                        }
                    } else {
                        picker.setVisible(false, forFirstResponder: canvas)
                        if canvas.isFirstResponder {
                            canvas.resignFirstResponder()
                        }
                    }
                }
            }
        }

        func detachToolPicker(from canvas: PKCanvasView) {
            if let picker = currentPicker {
                picker.setVisible(false, forFirstResponder: canvas)
                picker.removeObserver(canvas)
                picker.removeObserver(self)
            } else if let window = canvas.window, let shared = PKToolPicker.shared(for: window) {
                shared.setVisible(false, forFirstResponder: canvas)
                shared.removeObserver(canvas)
                shared.removeObserver(self)
            }
            if canvas.isFirstResponder {
                canvas.resignFirstResponder()
            }
            observedCanvas = nil
            lastSyncedVisibility = nil
        }

        func toolPickerVisibilityDidChange(_ toolPicker: PKToolPicker) {
            let nowVisible = toolPicker.isVisible
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if self.parent.isToolPickerVisible != nowVisible {
                    self.lastSyncedVisibility = nowVisible
                    self.parent.isToolPickerVisible = nowVisible
                }
            }
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let data = canvasView.drawing.strokes.isEmpty ? nil : canvasView.drawing.dataRepresentation()
            if parent.drawingData != data {
                parent.drawingData = data
            }
        }
    }
}
#endif
