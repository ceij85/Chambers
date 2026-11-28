import SwiftUI
#if canImport(PencilKit) && os(iOS)
import PencilKit
#endif

// MARK: - Guided Case Briefing Split Workspace (Oxford Editorial + Sterling Bridge)
// - Oxford Editorial typography (Baskerville + Avenir Next) & sharp ink contrast
// - Clean translucent editorial notes canvas (no solid-black box)
// - Fixed top spacing under segmented controls (zero top clipping)
// - Sterling Bridge: on-the-fly PDF breakdown from page-indexed chunks, 1-tap verified
//   chunk jumps, and explicit Human Review flags (strictly gated by STRICT_NO_AI & offline mode)

private final class GuidedWorkspaceUIState: ObservableObject {
    @Published var pendingSelection: PendingPDFSelection?
    @Published var selectedSpeakerRole: SourceSpeakerRole = .majority
    @Published var focusedAnchor: SourceAnchor?
    @Published var pageJumpRequest: PDFPageJumpRequest?
    @Published var currentPDFPage: Int = 0
    @Published var swapPanesForLeftHand: Bool = false
    @Published var showScratchpad: Bool = false
    @Published var activeRoom: GuidedBriefWorkspaceView.GuidedWorkspaceRoom = .brief
    @Published var compactPane: GuidedBriefWorkspaceView.CompactPane = .notes
    @Published var peekHoldingInTeach: Bool = false
}

public struct GuidedBriefWorkspaceView: View {
    @Binding public var brief: GuidedCaseBrief
    public let pdfURL: URL
    public let isSterlingAvailable: Bool
    public let isBreakingDown: Bool
    public let sterlingStatusMessage: String?
    public let sterlingErrorMessage: String?
    public let isVoiceAvailable: Bool
    public let isVoiceActive: Bool
    public let onAskSterlingBreakdown: (() -> Void)?
    public let onSpeakText: ((String) -> Void)?
    public let onStopVoice: (() -> Void)?
    public let onPersist: (GuidedCaseBrief) -> Void

    @StateObject private var ui = GuidedWorkspaceUIState()

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    public enum GuidedWorkspaceRoom: String, CaseIterable, Identifiable {
        case brief = "Brief"
        case teach = "Teach"
        case challenge = "Challenge"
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
        isSterlingAvailable: Bool = false,
        isBreakingDown: Bool = false,
        sterlingStatusMessage: String? = nil,
        sterlingErrorMessage: String? = nil,
        isVoiceAvailable: Bool = false,
        isVoiceActive: Bool = false,
        onAskSterlingBreakdown: (() -> Void)? = nil,
        onSpeakText: ((String) -> Void)? = nil,
        onStopVoice: (() -> Void)? = nil,
        onPersist: @escaping (GuidedCaseBrief) -> Void
    ) {
        self._brief = brief
        self.pdfURL = pdfURL
        self.isSterlingAvailable = isSterlingAvailable
        self.isBreakingDown = isBreakingDown
        self.sterlingStatusMessage = sterlingStatusMessage
        self.sterlingErrorMessage = sterlingErrorMessage
        self.isVoiceAvailable = isVoiceAvailable
        self.isVoiceActive = isVoiceActive
        self.onAskSterlingBreakdown = onAskSterlingBreakdown
        self.onSpeakText = onSpeakText
        self.onStopVoice = onStopVoice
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
        .background(ChambersEditorialTheme.paperCanvas.ignoresSafeArea())
        .tint(ChambersEditorialTheme.accent)
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Picker("Room", selection: $ui.activeRoom) {
                    ForEach(GuidedWorkspaceRoom.allCases) { room in
                        Text(room.rawValue).tag(room)
                    }
                }
                .pickerStyle(.segmented)

                Button {
                    ui.swapPanesForLeftHand.toggle()
                } label: {
                    Label(
                        ui.swapPanesForLeftHand ? "Opinion on Left" : "Swap Panes",
                        systemImage: ui.swapPanesForLeftHand
                            ? "rectangle.lefthalf.inset.filled"
                            : "rectangle.righthalf.inset.filled"
                    )
                }
                .help("Swap opinion and writing panes for left- or right-handed use")
            }
        }
    }

    // MARK: - Split Layout (iPad & Mac)

    @ViewBuilder
    private var splitLayout: some View {
        #if os(macOS)
        HSplitView {
            if ui.swapPanesForLeftHand {
                rightWorkspacePane.frame(minWidth: 380)
                leftPDFPane.frame(minWidth: 420)
            } else {
                leftPDFPane.frame(minWidth: 420)
                rightWorkspacePane.frame(minWidth: 380)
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
            .padding(.top, 12)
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
                Text("Margin Scratchpad · \(brief.activeStep.title)")
                    .font(ChambersEditorialTheme.stepHeadingFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                #if canImport(PencilKit) && os(iOS)
                PencilScratchpadCanvas(
                    drawingData: Binding(
                        get: { brief.entries[brief.activeStep]?.pencilDrawingData },
                        set: {
                            brief.setPencilDrawingData($0, for: brief.activeStep)
                            onPersist(brief)
                        }
                    )
                )
                .frame(minHeight: 360)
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
    }

    // MARK: - Left Pane: Read-Only Judicial Opinion PDF

    private var leftPDFPane: some View {
        VStack(spacing: 0) {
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
                HStack {
                    Text(brief.document.title)
                        .font(ChambersEditorialTheme.captionFont)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        .lineLimit(1)
                    Spacer()
                    Text("Page \(ui.currentPDFPage + 1) of \(max(brief.document.pageCount, 1))")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(ChambersEditorialTheme.paperElevated)
            }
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

    // MARK: - Right Pane: Editorial Workspace (Brief / Teach / Challenge)

    private var rightWorkspacePane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                caseHeader

                switch ui.activeRoom {
                case .brief:
                    sterlingBridgePanel
                    guidedBriefStepView
                case .teach:
                    teachRoomView
                case .challenge:
                    challengeRoomView
                }
            }
            .frame(maxWidth: ChambersEditorialTheme.readableMaxWidth, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(ChambersEditorialTheme.paperCanvas)
    }

    private var caseHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(brief.document.title)
                .font(ChambersEditorialTheme.caseTitleFont)
                .foregroundStyle(ChambersEditorialTheme.inkPrimary)

            HStack(spacing: 12) {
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

                Spacer()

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

                Text("\(brief.completedRequiredStepCount)/\(brief.totalRequiredStepCount) steps")
                    .font(ChambersEditorialTheme.pinMonoFont)
                    .foregroundStyle(ChambersEditorialTheme.inkTertiary)
            }

            Divider()
                .overlay(ChambersEditorialTheme.hairline)
                .padding(.top, 4)
        }
    }

    // MARK: - Sterling Bridge Panel (On-the-Fly PDF Breakdown + Verified Chunks + Human Review)

    private var sterlingBridgePanel: some View {
        let isLockedByPolicy = brief.resolvedPolicyMode == .strictNoAI
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sterling Bridge")
                        .font(ChambersEditorialTheme.proseMediumFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text(
                        isLockedByPolicy
                            ? "Locked under Strict No AI — offline briefing & PDF quoting remain active."
                            : (isSterlingAvailable
                                ? "Break down this opinion on the fly from page-indexed chunks."
                                : "Connect your Mac or OMEN in Settings to run Sterling on this PDF.")
                    )
                    .font(ChambersEditorialTheme.captionFont)
                    .foregroundStyle(isLockedByPolicy ? ChambersEditorialTheme.caution : ChambersEditorialTheme.inkSecondary)
                }

                Spacer()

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
                            Text(isBreakingDown ? "Reading..." : (brief.sterlingBreakdown == nil ? "Ask Sterling" : "Refresh"))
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
                Text("\(breakdown.verifiedChunkCount)/\(breakdown.citedChunks.count) verbatim verified")
                    .font(ChambersEditorialTheme.pinMonoFont)
                    .foregroundStyle(ChambersEditorialTheme.verified)
                if !breakdown.humanReviewFlags.isEmpty {
                    Text("· \(breakdown.humanReviewFlags.count) for human review")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.caution)
                }
                Spacer()
                if isVoiceActive, let onStopVoice {
                    Button {
                        onStopVoice()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                    }
                    .font(ChambersEditorialTheme.captionFont)
                    .buttonStyle(.bordered)
                } else if isVoiceAvailable, brief.resolvedPolicyMode != .strictNoAI, let onSpeakText, !breakdown.overview.isEmpty {
                    Button {
                        onSpeakText(breakdown.overview)
                    } label: {
                        Label("Listen", systemImage: "speaker.wave.2.fill")
                    }
                    .font(ChambersEditorialTheme.captionFont)
                    .buttonStyle(.bordered)
                }
                Button("Fill Empty Steps") {
                    applySterlingDraftToEmptySteps(breakdown)
                }
                .font(ChambersEditorialTheme.captionFont)
                .buttonStyle(.bordered)
            }

            if !breakdown.overview.isEmpty {
                Text(breakdown.overview)
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineSpacing(3)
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
                                    Text(chunk.step.shortLabel)
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                                    Text("· \(chunk.speakerRole.rawValue)")
                                        .font(ChambersEditorialTheme.captionFont)
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                    Spacer()
                                    Text(chunk.verificationStatus.label)
                                        .font(ChambersEditorialTheme.pinMonoFont)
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
                            .background(ChambersEditorialTheme.paperSubtle.opacity(0.65), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                            .background(ChambersEditorialTheme.caution.opacity(0.10), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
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

    // MARK: - Guided Brief (One Step at a Time)

    private var guidedBriefStepView: some View {
        VStack(alignment: .leading, spacing: 18) {
            stepProgressRail

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(brief.activeStep.title)
                        .font(ChambersEditorialTheme.stepHeadingFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    if brief.activeStep.isOptionalForCompletion {
                        Text("Optional")
                            .font(ChambersEditorialTheme.captionFont)
                            .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                    }
                    Spacer()
                    Text("\(brief.activeStep.index + 1) / \(GuidedBriefStep.allCases.count)")
                        .font(ChambersEditorialTheme.pinMonoFont)
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }

                Text(brief.activeStep.guidingPrompt)
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    .lineSpacing(3)
            }

            // Clean translucent editorial canvas (replaces harsh solid-black box)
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
            .frame(minHeight: 170)
            .padding(12)
            .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
            )

            pinnedAnchorsSection(for: brief.activeStep)

            #if canImport(PencilKit) && os(iOS)
            if horizontalSizeClass != .compact {
                DisclosureGroup("Margin Scratchpad (Apple Pencil)", isExpanded: $ui.showScratchpad) {
                    PencilScratchpadCanvas(
                        drawingData: Binding(
                            get: { brief.entries[brief.activeStep]?.pencilDrawingData },
                            set: {
                                brief.setPencilDrawingData($0, for: brief.activeStep)
                                onPersist(brief)
                            }
                        )
                    )
                    .frame(height: 220)
                    .background(ChambersEditorialTheme.notesCanvasFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(ChambersEditorialTheme.notesCanvasBorder, lineWidth: 1)
                    )
                    .padding(.top, 8)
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
            }
            .buttonStyle(.bordered)
            .disabled(idx == 0)

            Spacer()

            if idx < all.count - 1 {
                Button {
                    brief.activeStep = all[idx + 1]
                } label: {
                    Label("Next: \(all[idx + 1].shortLabel)", systemImage: "chevron.right")
                }
                .buttonStyle(.borderedProminent)
            } else {
                Button {
                    ui.activeRoom = .teach
                } label: {
                    Label("Continue to Teach", systemImage: "book.pages")
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - Teach Room

    private var teachRoomView: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Explain It in Your Own Words")
                    .font(ChambersEditorialTheme.stepHeadingFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                Text("Without copying from the opinion, explain how the court moved from the facts and rule to its holding as if teaching a classmate.")
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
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

    // MARK: - Challenge Room

    private var challengeRoomView: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Independent Reasoning Self-Check")
                    .font(ChambersEditorialTheme.stepHeadingFont)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                Text("Stress-test your brief before class. Chambers structures these questions offline—you verify each answer against the opinion.")
                    .font(ChambersEditorialTheme.promptFont)
                    .foregroundStyle(ChambersEditorialTheme.inkSecondary)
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
                            ui.activeRoom = .brief
                        }
                        .font(ChambersEditorialTheme.captionFont)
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
}

#if canImport(PencilKit) && os(iOS)
private struct PencilScratchpadCanvas: UIViewRepresentable {
    @Binding var drawingData: Data?

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawingPolicy = .pencilOnly
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.delegate = context.coordinator
        if let data = drawingData, let drawing = try? PKDrawing(data: data) {
            canvas.drawing = drawing
        }
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        if let data = drawingData,
           let incoming = try? PKDrawing(data: data),
           incoming.dataRepresentation() != uiView.drawing.dataRepresentation() {
            uiView.drawing = incoming
        } else if drawingData == nil && !uiView.drawing.strokes.isEmpty {
            uiView.drawing = PKDrawing()
        }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let parent: PencilScratchpadCanvas
        init(parent: PencilScratchpadCanvas) { self.parent = parent }
        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            let data = canvasView.drawing.strokes.isEmpty ? nil : canvasView.drawing.dataRepresentation()
            if parent.drawingData != data {
                parent.drawingData = data
            }
        }
    }
}
#endif
