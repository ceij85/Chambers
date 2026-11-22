import SwiftUI

// MARK: - Unverified Study Material Guardrail & Failed Run Diagnostic Card

struct UnverifiedStudyMaterialWarning: View {
    let record: DeferredLearningRecord

    var body: some View {
        ScholarCard(accentBorder: ScholarPalette.danger, padding: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(ScholarPalette.danger)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    ScholarEyebrow(text: "Unverified Draft — Not Verified Study Material")
                    Text("This session failed deterministic verification (\(record.verification.citationsVerifiedCount)/\(record.verification.citationsTotalCount) citations verified). Treat this Teaching & Challenge content as an unverified draft until you audit each quote against the pinned PDF.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .lineSpacing(3)
                }
            }
        }
    }
}

struct FailedRunDiagnosticView: View {
    let notice: FailedRunNotice
    let onReturnToSaved: () -> Void

    var body: some View {
        ScholarCard(accentBorder: ScholarPalette.danger, padding: 22) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    ScholarPill(text: "RUN FAILED — FAIL CLOSED", tint: ScholarPalette.danger, monospaced: true)
                    ScholarPill(text: notice.engineLabel, tint: ScholarPalette.warning, monospaced: true)
                    Spacer()
                }
                Text("Could not complete analysis for \(notice.sourceFileName)")
                    .font(ScholarType.sectionTitle)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                Text("No unverified or cross-case output was attached to this file. Your previous saved sessions remain untouched in the Deferred Learning Queue.")
                    .font(ScholarType.body)
                    .foregroundStyle(ScholarPalette.inkSecondary)

                Text(notice.errorMessage)
                    .font(ScholarType.mono)
                    .foregroundStyle(ScholarPalette.inkPrimary)
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(ScholarPalette.canvasDeep.opacity(0.75))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(ScholarPalette.danger.opacity(0.35), lineWidth: 1)
                            )
                    )

                Button(action: onReturnToSaved) {
                    Text("Return to Saved Sessions")
                        .font(ScholarType.bodyMedium)
                        .foregroundStyle(ScholarPalette.inkPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .scholarGlassInteractive(tint: ScholarPalette.brass, cornerRadius: 999)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
