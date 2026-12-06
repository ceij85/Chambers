import AppKit
import CharlesProMacCore
import SwiftUI
import class CharlesProShared.CharlesProMobileStore
import struct CharlesProShared.CharlesProAppleRootView
import struct CharlesProShared.ChambersBuildInfo

@main
struct CharlesProMacApp: App {
    @StateObject private var store = CharlesProStore()
    @StateObject private var earlStore = CharlesProMobileStore()

    init() {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("Charles Pro — \(ChambersBuildInfo.current.compactVersion)") {
            CharlesProRootView(store: store)
                .frame(minWidth: 1120, minHeight: 740)
                .preferredColorScheme(.dark)
        }
        .windowStyle(.automatic)
        .commands {
            EarlWorkspaceCommands()
            CommandGroup(replacing: .appInfo) {
                Button("About Chambers") {
                    NSApplication.shared.orderFrontStandardAboutPanel(options: [
                        .applicationName: "Chambers",
                        .applicationVersion: ChambersBuildInfo.current.version,
                        .version: ChambersBuildInfo.current.build
                    ])
                }
            }
        }

        WindowGroup("Chambers — Earl Grey · \(ChambersBuildInfo.current.compactVersion)", id: "earl-grey") {
            CharlesProAppleRootView(store: earlStore)
                .frame(minWidth: 900, minHeight: 680)
        }
    }
}

private struct EarlWorkspaceCommands: Commands {
    @Environment(\.openWindow) private var openWindow
    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("Open Earl Grey Workspace") { openWindow(id: "earl-grey") }
                .keyboardShortcut("e", modifiers: [.command, .shift])
        }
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
    @Environment(\.openWindow) private var openWindow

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
                    Text(ChambersBuildInfo.current.displayVersion)
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.inkMuted)
                }
                .padding(.top, 8)

                Button { openWindow(id: "earl-grey") } label: {
                    Label("Earl Grey Workspace", systemImage: "bubble.left.and.text.bubble.right")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.brass)
                }
                .buttonStyle(.plain)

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
                            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                            Text("Subject / Folder Tag (Optional)")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            TextField("e.g., Con Law, Civ Pro, AI Law", text: $store.courseName)
                                .textFieldStyle(.plain)
                                .font(ScholarType.body)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(inputFieldBackground)
                        }


                        VStack(alignment: .leading, spacing: 4) {
                            Text("Workspace Course Policy")
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkMuted)
                            Picker("", selection: $store.policyMode) {
                                ForEach(CoursePolicyMode.allCases) { mode in
                                    Text(mode.label).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .tint(store.policyMode == .strictNoAI ? ScholarPalette.danger : ScholarPalette.brass)
                            Text(store.policyMode.guidance)
                                .font(ScholarType.caption)
                                .foregroundStyle(store.policyMode == .strictNoAI ? ScholarPalette.danger : ScholarPalette.inkMuted)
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
                            .contentShape(Capsule())
                            .scholarGlassInteractive(
                                tint: store.policyMode == .strictNoAI ? ScholarPalette.inkMuted : ScholarPalette.brass,
                                cornerRadius: 999
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isRunning || store.selectedSourceURL == nil)
                    }
                }

                // Deferred Learning Queue (non-destructive Clear/Archive + per-item right-click archive)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        ScholarEyebrow(text: "Deferred Learning Queue")
                        Text("\(store.records.count)")
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                        Spacer()
                        if !store.records.isEmpty {
                            Button("Clear") {
                                store.archiveDeferredQueue()
                            }
                            .font(ScholarType.caption)
                            .foregroundStyle(ScholarPalette.brass)
                            .buttonStyle(.plain)
                            .help("Archive queued items safely to saved_sessions/archived without deleting data")
                        }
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

                // iCloud Drive .json Mirror Card (syncs Mac briefs cleanly to iPhone Duo / iPad)
                ScholarCard(padding: 13) {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 8) {
                            ScholarEyebrow(text: "iCloud Drive Mirror")
                            Spacer()
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { store.iCloudMirrorEnabled },
                                    set: { store.setICloudMirrorEnabled($0) }
                                )
                            )
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .tint(ScholarPalette.brass)
                        }

                        HStack(spacing: 6) {
                            Circle()
                                .fill(
                                    !store.iCloudMirrorEnabled
                                        ? ScholarPalette.inkMuted
                                        : (store.iCloudMirrorAvailable ? ScholarPalette.verified : ScholarPalette.warning)
                                )
                                .frame(width: 7, height: 7)
                            Text(store.iCloudMirrorStatusText)
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkSecondary)
                                .lineLimit(2)
                        }

                        Text("iCloud Drive/CharlesPro/Sessions")
                            .font(ScholarType.mono)
                            .foregroundStyle(ScholarPalette.inkMuted)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        HStack(spacing: 8) {
                            Button {
                                store.syncSessionsToICloudDrive(userInitiated: true)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                    Text("Sync Now")
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .contentShape(Capsule())
                                .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.revealICloudMirrorFolder()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "folder")
                                    Text("Reveal")
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .contentShape(Capsule())
                                .scholarGlassInteractive(tint: nil, cornerRadius: 999)
                            }
                            .buttonStyle(.plain)
                            .help("Open iCloud Drive/CharlesPro/Sessions in Finder")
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
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .scholarGlassInteractive(
                tint: isSelected ? ScholarPalette.brass : nil,
                cornerRadius: 14
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Archive & Remove from Queue") {
                store.archiveSingleRecord(rec.recordId)
            }
        }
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
            } else if store.activeStage == .outlinesStage {
                ScrollView {
                    OutlinesStageView(store: store)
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
                        case .outlinesStage:
                            OutlinesStageView(store: store)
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

        let activeCourseLabel: String = {
            let raw = store.failedRun?.courseName ?? store.selectedRecord?.courseName ?? store.courseName
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "General Study" : trimmed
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
                        ScholarEyebrow(text: activeCourseLabel)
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
                VStack(alignment: .trailing, spacing: 6) {
                    Text(store.statusLine)
                        .font(ScholarType.caption)
                        .foregroundStyle(ScholarPalette.inkMuted)
                    if let rec = store.selectedRecord {
                        HStack(spacing: 8) {
                            Menu {
                                ForEach(CoursePolicyMode.allCases) { mode in
                                    Button {
                                        store.updateSelectedRecordPolicy(mode)
                                    } label: {
                                        if rec.resolvedPolicyMode == mode {
                                            Label(mode.label, systemImage: "checkmark")
                                        } else {
                                            Text(mode.label)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: rec.resolvedPolicyMode == .strictNoAI ? "lock.shield.fill" : "shield.checkered")
                                    Text(rec.resolvedPolicyMode.shortLabel)
                                }
                                .font(ScholarType.monoBold)
                                .foregroundStyle(rec.resolvedPolicyMode == .strictNoAI ? ScholarPalette.danger : ScholarPalette.inkPrimary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .contentShape(Capsule())
                                .scholarGlassInteractive(tint: rec.resolvedPolicyMode == .strictNoAI ? ScholarPalette.danger : nil, cornerRadius: 999)
                            }
                            .menuStyle(.borderlessButton)
                            .help("Change course AI policy for this saved case")

                            Button {
                                store.copySelectedAnalysis()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "doc.on.doc")
                                    Text("Copy")
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .contentShape(Capsule())
                                .scholarGlassInteractive(tint: nil, cornerRadius: 999)
                            }
                            .buttonStyle(.plain)
                            .help("Copy clean formatted brief for Pages or Word")

                            Button {
                                store.exportSelectedAnalysis()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "square.and.arrow.down")
                                    Text("Save (.md)")
                                }
                                .font(ScholarType.caption)
                                .foregroundStyle(ScholarPalette.inkPrimary)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .contentShape(Capsule())
                                .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            stageButtonsRow
        }
        .padding(.horizontal, 26)
        .padding(.top, 18)
        .padding(.bottom, 14)
    }

    private var stageButtonsRow: some View {
        HStack(spacing: 10) {
            ForEach(Array(WorkspaceStage.allCases.enumerated()), id: \.element.id) { idx, stage in
                let selected = store.activeStage == stage
                Button {
                    store.failedRun = nil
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
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .scholarGlassInteractive(
                        tint: selected ? ScholarPalette.brass : nil,
                        cornerRadius: 14
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(String(idx + 1))), modifiers: .command)
            }
            Spacer()
        }
    }
}
