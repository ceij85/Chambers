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
                .frame(minWidth: 1080, minHeight: 720)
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
                    .frame(width: 310)

                Rectangle()
                    .fill(ScholarPalette.hairline)
                    .frame(width: 1)

                ScholarMainWorkspaceView(store: store)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

// MARK: - Left Sidebar: Case Intake + Syllabus Policy + Deferred Learning Queue

struct ScholarSidebarView: View {
    @ObservedObject var store: CharlesProStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Brand Identity (Single Unified Typography)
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

                // Intake Card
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
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(ScholarPalette.canvasDeep.opacity(0.65))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
                                    )
                            )
                        }
                        .buttonStyle(.plain)

                        // Optional PDF Page Range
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

                        // Course Label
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

                        // Syllabus AI Policy Guardrail
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Syllabus AI Policy")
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

                        // Local Engine Gear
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

                        // Single Primary Action Button
                        Button {
                            store.runAnalysis()
                        } label: {
                            HStack {
                                if store.isRunning {
                                    ProgressView()
                                        .controlSize(.small)
                                        .tint(ScholarPalette.canvasDeep)
                                }
                                Text(store.isRunning ? "Analyzing Locally..." : "Run Do → Teach")
                                    .font(ScholarType.bodyMedium)
                                    .foregroundStyle(ScholarPalette.canvasDeep)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                Capsule().fill(
                                    store.policyMode == .strictNoAI
                                        ? ScholarPalette.inkMuted
                                        : ScholarPalette.brass
                                )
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
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(ScholarPalette.canvasDeep.opacity(0.65))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(ScholarPalette.hairline, lineWidth: 1)
            )
    }

    private func sessionRow(_ rec: DeferredLearningRecord) -> some View {
        let isSelected = rec.recordId == store.selectedRecordId
        let tint: Color = rec.verification.isPassed ? ScholarPalette.verified : ScholarPalette.warning

        return Button {
            store.selectedRecordId = rec.recordId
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
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected ? ScholarPalette.brassSoft : ScholarPalette.surfaceOpaque.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? ScholarPalette.brass.opacity(0.55) : ScholarPalette.hairline,
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Main Workspace: Unified Header + Clean 3-Stage Progression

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
                .background(ScholarPalette.danger.opacity(0.16))
            }

            if let record = store.selectedRecord {
                // Consistent Scholarly Header (Zero Random Blue Bars)
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                ScholarEyebrow(text: record.courseName)
                                Text("·")
                                    .foregroundStyle(ScholarPalette.inkMuted)
                                Text(record.policyMode)
                                    .font(ScholarType.mono)
                                    .foregroundStyle(ScholarPalette.inkMuted)
                            }
                            Text(record.sourceTitle)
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

                    // Clean 3-Step Pedagogy Selector: DO -> TEACH -> CHALLENGE
                    HStack(spacing: 8) {
                        ForEach(WorkspaceStage.allCases) { stage in
                            let selected = store.activeStage == stage
                            Button {
                                store.activeStage = stage
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(stage.rawValue)
                                        .font(ScholarType.eyebrow)
                                        .tracking(1.0)
                                        .foregroundStyle(selected ? ScholarPalette.canvasDeep : ScholarPalette.brass)
                                    Text(stage.subtitle)
                                        .font(ScholarType.caption)
                                        .foregroundStyle(selected ? ScholarPalette.canvasDeep.opacity(0.85) : ScholarPalette.inkSecondary)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(selected ? ScholarPalette.brass : ScholarPalette.surfaceOpaque.opacity(0.6))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                .strokeBorder(
                                                    selected ? ScholarPalette.brass : ScholarPalette.hairline,
                                                    lineWidth: 1
                                                )
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                }
                .padding(.horizontal, 26)
                .padding(.top, 20)
                .padding(.bottom, 14)

                Rectangle()
                    .fill(ScholarPalette.hairline)
                    .frame(height: 1)

                ScrollView {
                    Group {
                        switch store.activeStage {
                        case .doStage:
                            DoStageView(record: record)
                        case .teachStage:
                            TeachStageView(record: record)
                        case .challengeStage:
                            ChallengeStageView(store: store, record: record)
                        }
                    }
                    .padding(26)
                }
            } else {
                EmptyStudyStateView {
                    store.chooseSourceFile()
                }
            }
        }
    }
}
