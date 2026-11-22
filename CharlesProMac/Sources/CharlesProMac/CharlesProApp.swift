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
        .windowStyle(.hiddenTitleBar)
    }
}

struct CharlesProRootView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        ZStack {
            ScholarBackdrop()

            HStack(spacing: 0) {
                ScholarSidebarView(store: store)
                    .frame(width: 320)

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
                .padding(.top, 12)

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

                // Deferred Learning Queue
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
        let tint: Color = rec.verification.isPassed ? ScholarPalette.verified : ScholarPalette.warning

        return Button {
            store.selectedRecordId = rec.recordId
            if store.activeStage == .askStage {
                // Keep Ask Charles active if user is currently chatting, otherwise show DO
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top) {
                    Text(rec.sourceTitle)
                        .font(ScholarType.bodyMedium)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 6)
                    Circle()
                        .fill(tint)
                        .frame(width: 7, height: 7)
                        .padding(.top, 5)
                }
                HStack {
                    Text(rec.courseName)
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.inkMuted)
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

            // Always show the unified header + stage bar so Ask Charles is one click away
            workspaceHeader

            Rectangle()
                .fill(ScholarPalette.hairline)
                .frame(height: 1)

            if store.activeStage == .askStage {
                ScrollView {
                    AskCharlesStageView(store: store)
                        .padding(26)
                }
            } else if let record = store.selectedRecord {
                ScrollView {
                    Group {
                        switch store.activeStage {
                        case .doStage:
                            DoStageView(record: record)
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        ScholarEyebrow(text: store.selectedRecord?.courseName ?? store.courseName)
                        Text("·")
                            .foregroundStyle(ScholarPalette.inkMuted)
                        Text(store.selectedRecord?.policyMode ?? store.policyMode.rawValue)
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                    }
                    Text(store.selectedRecord?.sourceTitle ?? "Charles Pro Desk")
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
        .padding(.top, 20)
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
