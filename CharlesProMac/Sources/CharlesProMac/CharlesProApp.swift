import AppKit
import SwiftUI

@main
struct CharlesProMacApp: App {
    @StateObject private var store = CharlesProStore()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Charles Pro") {
            CharlesProRootView(store: store)
                .frame(minWidth: 1120, minHeight: 740)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.automatic)
    }
}

struct CharlesProRootView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        ZStack {
            ScholarBackdrop()

            HStack(spacing: 0) {
                ScholarSidebarView(store: store)
                    .frame(width: 325)

                Rectangle()
                    .fill(ScholarPalette.hairline)
                    .frame(width: 1)

                ScholarMainWorkspaceView(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Left Sidebar: Case Intake + Syllabus Guardrail + Deferred Learning Queue

struct ScholarSidebarView: View {
    @ObservedObject var store: CharlesProStore

    private static let isoIn: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoInNoFrac = ISO8601DateFormatter()

    private static let shortDate: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MMM d, h:mm a"
        return f
    }()

    private func formattedTimestamp(_ raw: String) -> String {
        if let d = Self.isoIn.date(from: raw) ?? Self.isoInNoFrac.date(from: raw) {
            return Self.shortDate.string(from: d)
        }
        return String(raw.prefix(16))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    ScholarEyebrow(text: "Local Academic Assistant")
                    Text("Charles Pro")
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                    Text("Law Student & Tech Attorney Desk")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.inkMuted)
                }
                .padding(.top, 8)

                // Intake Card (Liquid Glass)
                ScholarCard(padding: 15) {
                    VStack(alignment: .leading, spacing: 12) {
                        ScholarEyebrow(text: "Case Intake")

                        Button {
                            store.chooseSourceFile()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "doc.text")
                                    .foregroundStyle(ScholarPalette.brass)
                                Text(store.selectedSourceURL?.lastPathComponent ?? "Choose PDF, Markdown, or Text")
                                    .font(ScholarType.subhead)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .scholarGlassInteractive(tint: nil, cornerRadius: 10)
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                TextField("Start pg", text: $store.startPageText)
                                    .textFieldStyle(.plain)
                                    .font(ScholarType.mono)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(inputFieldBackground)

                                TextField("End pg", text: $store.endPageText)
                                    .textFieldStyle(.plain)
                                    .font(ScholarType.mono)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(inputFieldBackground)
                            }
                            Text("For 30B-A3B on 24 GB RAM, bound PDFs to 3–4 pages (or use 8B Duo).")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Course")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            TextField("e.g., 1L Torts or AI Law", text: $store.courseName)
                                .textFieldStyle(.plain)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(inputFieldBackground)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Course Assignment Policy")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            Picker("", selection: $store.policyMode) {
                                ForEach(CoursePolicyMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(ScholarPalette.brass)
                            Text(store.policyMode.guidance)
                                .font(ScholarType.caption)
                                .foregroundStyle(
                                    store.policyMode == .strictNoAI
                                        ? ScholarPalette.danger
                                        : ScholarPalette.inkMuted
                                )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Local Engine Gear")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            Picker("", selection: $store.engineOption) {
                                ForEach(LocalEngineOption.allCases) { opt in
                                    Text(opt.label).tag(opt)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(ScholarPalette.brass)
                        }

                        Button {
                            store.runAnalysis()
                        } label: {
                            HStack(spacing: 6) {
                                if store.isRunning {
                                    ProgressView()
                                        .controlSize(.small)
                                }
                                Text(store.isRunning ? "Analyzing Locally..." : "Run Do → Teach")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(ScholarPalette.inkPrimary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .scholarGlassInteractive(
                                tint: store.policyMode == .strictNoAI ? ScholarPalette.inkMuted : ScholarPalette.brass,
                                cornerRadius: 999
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isRunning || store.selectedSourceURL == nil)
                    }
                }

                // Deferred Learning Queue (All saved sessions preserved; timestamp + engine + verification state shown)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ScholarEyebrow(text: "Deferred Learning Queue")
                        Spacer()
                        Text("\(store.records.count)")
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                    }

                    if store.records.isEmpty {
                        Text("Completed analyses appear here for spaced Socratic review.")
                            .font(ScholarType.caption)
                            .foregroundStyle(ScholarPalette.inkMuted)
                    } else {
                        ForEach(store.records) { rec in
                            sessionRow(rec)
                        }
                    }
                }
            }
            .padding(18)
        }
    }

    private var inputFieldBackground: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(ScholarPalette.canvasDeep.opacity(0.55))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
            )
    }

    private func sessionRow(_ rec: DeferredLearningRecord) -> some View {
        let isSelected = rec.recordId == store.selectedRecordId
        let isVerified = rec.verification.isPassed
        let statusTint: Color = isVerified ? ScholarPalette.verified : ScholarPalette.warning

        return Button {
            store.selectRecord(rec.recordId)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    Text(rec.sourceTitle)
                        .font(ScholarType.bodyMedium)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Text(isVerified ? "VERIFIED" : "CHECK")
                        .font(ScholarType.monoBold)
                        .foregroundStyle(statusTint)
                }
                HStack(spacing: 6) {
                    Text(formattedTimestamp(rec.createdAt))
                        .font(ScholarType.mono)
                        .foregroundStyle(ScholarPalette.inkMuted)
                    Text("·")
                        .foregroundStyle(ScholarPalette.inkMuted)
                    Text(rec.analysis.engineUsed.replacingOccurrences(of: "mlx-local:", with: ""))
                        .font(ScholarType.mono)
                        .foregroundStyle(ScholarPalette.inkSecondary)
                    Spacer()
                    Text(rec.reviewCompleted ? "Reviewed" : "Due")
                        .font(ScholarType.mono)
                        .foregroundStyle(rec.reviewCompleted ? ScholarPalette.verified : ScholarPalette.brass)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .scholarGlassInteractive(
                tint: isSelected ? ScholarPalette.brass : nil,
                cornerRadius: 14
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Main Workspace: Unified Header + Liquid Glass 4-Tab Bar

struct ScholarMainWorkspaceView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let error = store.errorBanner {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(ScholarPalette.danger)
                    Text(error)
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .textSelection(.enabled)
                    Spacer()
                    Button("Dismiss") {
                        store.errorBanner = nil
                    }
                    .font(ScholarType.caption)
                    .foregroundStyle(ScholarPalette.brass)
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(ScholarPalette.danger.opacity(0.18))
            }

            workspaceHeader

            Rectangle()
                .fill(ScholarPalette.hairline)
                .frame(height: 1)

            if store.activeStage == .askStage {
                ScrollView {
                    AskCharlesStageView(store: store)
                        .padding(26)
                }
            } else if let failed = store.failedRun {
                ScrollView {
                    FailedRunDiagnosticView(notice: failed) {
                        store.failedRun = nil
                        store.selectedRecordId = store.records.first?.recordId
                    }
                    .padding(26)
                }
            } else if let record = store.selectedRecord {
                ScrollView {
                    Group {
                        switch store.activeStage {
                        case .doStage:
                            DoStageView(store: store, record: record)
                        case .teachStage:
                            TeachStageView(record: record)
                        case .challengeStage:
                            ChallengeStageView(store: store, record: record)
                        case .askStage:
                            AskCharlesStageView(store: store)
                        }
                    }
                    .padding(26)
                }
            } else {
                EmptyStudyStateView(
                    onChooseFile: { store.chooseSourceFile() },
                    onAskDirectly: { store.activeStage = .askStage }
                )
            }
        }
    }

    private var workspaceHeader: some View {
        let activeTitle: String = {
            if let failed = store.failedRun {
                return failed.sourceFileName
            }
            return store.selectedRecord?.sourceTitle ?? "Charles Pro Desk"
        }()

        let intakeDiffersFromActive: Bool = {
            guard let staged = store.selectedSourceURL?.lastPathComponent,
                  let rec = store.selectedRecord,
                  store.failedRun == nil else {
                return false
            }
            return staged != rec.sourceTitle
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        ScholarEyebrow(text: store.failedRun?.courseName ?? store.selectedRecord?.courseName ?? store.courseName)
                        Text("·")
                            .foregroundStyle(ScholarPalette.inkMuted)
                        Text(store.selectedRecord?.policyMode ?? store.policyMode.rawValue)
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                        if intakeDiffersFromActive, let staged = store.selectedSourceURL?.lastPathComponent {
                            ScholarPill(
                                text: "SAVED RECORD (INTAKE STAGED: \(staged.prefix(24)))",
                                tint: ScholarPalette.warning,
                                monospaced: true
                            )
                        }
                    }
                    Text(activeTitle)
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .lineLimit(2)
                }
                Spacer()
                Text(store.statusLine)
                    .font(ScholarType.caption)
                    .foregroundStyle(ScholarPalette.inkMuted)
                    .padding(.top, 6)
            }

            stageBar
        }
        .padding(.horizontal, 26)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private var stageBar: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: 10) {
                stageButtonsRow
            }
        } else {
            stageButtonsRow
        }
    }

    private var stageButtonsRow: some View {
        HStack(spacing: 10) {
            ForEach(WorkspaceStage.allCases) { stage in
                let selected = store.activeStage == stage
                Button {
                    store.activeStage = stage
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stage.rawValue)
                            .font(ScholarType.eyebrow)
                            .tracking(1.0)
                            .foregroundStyle(selected ? ScholarPalette.brass : ScholarPalette.inkPrimary)
                        Text(stage.subtitle)
                            .font(ScholarType.caption)
                            .foregroundStyle(selected ? ScholarPalette.inkPrimary : ScholarPalette.inkSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .scholarGlassInteractive(
                        tint: selected ? ScholarPalette.brass : nil,
                        cornerRadius: 14
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
    }
}
