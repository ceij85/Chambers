import SwiftUI
#if canImport(PDFKit)
import PDFKit
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

#if os(iOS) || os(macOS)

public struct CourtFormsPracticeView: View {
    @ObservedObject var store: CharlesProMobileStore
    @ObservedObject var formsStore: CourtFormsPracticeStore
    @Environment(\.chambersBackdropStyle) private var backdropStyle
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    enum FormRoom: String, CaseIterable, Identifiable {
        case fields = "Fields"
        case practice = "Study & Q&A"
        var id: String { rawValue }
    }

    enum CompactPane: String, CaseIterable {
        case workspace = "Workspace"
        case preview = "Form PDF"
    }

    @State private var activeRoom: FormRoom = .fields
    @State private var compactPane: CompactPane = .workspace
    @State private var isPDFExpanded: Bool = false
    @State private var targetPageIndex: Int? = nil
    @State private var refreshToken: UUID = UUID()
    @State private var exportURL: URL? = nil

    public init(store: CharlesProMobileStore) {
        self.store = store
        self.formsStore = store.courtFormsStore
    }

    private var themeAccent: Color { backdropStyle.themeAccent }

    public var body: some View {
        Group {
            if let form = formsStore.selectedForm {
                #if os(iOS)
                if horizontalSizeClass == .compact {
                    compactLayout(for: form)
                } else {
                    splitLayout(for: form)
                }
                #else
                splitLayout(for: form)
                #endif
            } else {
                emptyState
            }
        }
        .background(Color.clear)
        .onChange(of: formsStore.selectedFormId) { _, _ in
            targetPageIndex = nil
            isPDFExpanded = false
            refreshExportURL()
        }
        .onAppear {
            refreshExportURL()
        }
    }

    private func refreshExportURL() {
        guard let form = formsStore.selectedForm else {
            exportURL = nil
            return
        }
        exportURL = formsStore.prepareCleanExportPDF(for: form)
        refreshToken = UUID()
    }

    // MARK: - Empty State

    private var emptyState: some View {
        ScrollView {
            ScholarCard(padding: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    ChambersBrandHeader(large: false)
                    Text("Open a court form.")
                        .font(ScholarType.displayTitle)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("Search all official Illinois court forms in the built-in archive catalog, pull Federal forms, or open PDFs from Files and external SSDs. Complete fillable fields cleanly, export unmarked PDFs, and discuss procedure with Earl Grey.")
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)

                    ChambersGlassContainer(spacing: 12) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) {
                                pullFormButton
                                importFileButton
                            }
                            VStack(alignment: .leading, spacing: 10) {
                                pullFormButton
                                importFileButton
                            }
                        }
                    }
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: 920, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .chambersInteractiveScroll()
    }

    private var pullFormButton: some View {
        Button {
            store.showCourtFormSearchSheet = true
        } label: {
            Label("Pull Court Form", systemImage: "doc.plaintext")
                .font(ScholarType.bodyMedium)
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    private var importFileButton: some View {
        Button {
            store.showCourtFormFileImporter = true
        } label: {
            Label("Import PDF", systemImage: "doc.badge.plus")
                .font(ScholarType.bodyMedium)
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .chambersGlassAction(prominent: true, tint: themeAccent)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Split & Compact Layouts

    @ViewBuilder
    private func splitLayout(for form: CourtFormItem) -> some View {
        if isPDFExpanded {
            pdfPane(for: form)
        } else {
            #if os(macOS)
            HSplitView {
                pdfPane(for: form).frame(minWidth: 420)
                workspacePane(for: form).frame(minWidth: 360)
            }
            #else
            HStack(spacing: 0) {
                pdfPane(for: form)
                Divider().overlay(ChambersEditorialTheme.hairline)
                workspacePane(for: form)
            }
            #endif
        }
    }

    private func compactLayout(for form: CourtFormItem) -> some View {
        VStack(spacing: 0) {
            Picker("View", selection: $compactPane) {
                ForEach(CompactPane.allCases, id: \.self) { pane in
                    Text(pane.rawValue).tag(pane)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 8)

            Divider().overlay(ChambersEditorialTheme.hairline)

            if compactPane == .preview {
                pdfPane(for: form)
            } else {
                workspacePane(for: form)
            }
        }
    }

    // MARK: - Left Pane: Live Form PDF + Clean Share Export

    private func pdfPane(for form: CourtFormItem) -> some View {
        VStack(spacing: 0) {
            #if canImport(PDFKit)
            CourtFormPDFViewer(
                sourceURL: formsStore.sourcePDFURL(for: form),
                textValues: form.textValues,
                boolValues: form.boolValues,
                targetPageIndex: targetPageIndex,
                refreshToken: refreshToken
            )
            #else
            ContentUnavailableView("PDF Viewer Unavailable", systemImage: "doc.text")
            #endif

            ChambersGlassContainer(spacing: 8) {
                HStack(spacing: 10) {
                    Text(form.title)
                        .font(ChambersEditorialTheme.captionFont)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineLimit(1)

                    Spacer()

                    if form.hasEdits {
                        Button("Clear") {
                            formsStore.clearAllFields(for: form.id)
                            refreshExportURL()
                        }
                        .font(ChambersEditorialTheme.captionFont.weight(.medium))
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .chambersGlassAction()
                        .buttonStyle(.plain)
                    }

                    if let shareURL = exportURL {
                        ShareLink(item: shareURL) {
                            Label("Send PDF", systemImage: "square.and.arrow.up")
                                .font(ChambersEditorialTheme.captionFont.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .chambersGlassAction(prominent: true, tint: themeAccent)
                        }
                        .buttonStyle(.plain)
                    }

                    #if os(iOS)
                    if horizontalSizeClass != .compact {
                        expandToggleButton
                    }
                    #else
                    expandToggleButton
                    #endif
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .chambersGlassWell(cornerRadius: 0)
            }
        }
    }

    private var expandToggleButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isPDFExpanded.toggle()
            }
        } label: {
            Label(
                isPDFExpanded ? "Split" : "Expand",
                systemImage: isPDFExpanded
                    ? "arrow.down.right.and.arrow.up.left"
                    : "arrow.up.left.and.arrow.down.right"
            )
            .font(ChambersEditorialTheme.captionFont)
            .foregroundStyle(ChambersEditorialTheme.inkPrimary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .chambersGlassAction()
        }
        .buttonStyle(.plain)
    }

    // MARK: - Right Pane: Fields + Practice & Q&A

    private func workspacePane(for form: CourtFormItem) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerSection(for: form)

                Picker("Room", selection: $activeRoom) {
                    ForEach(FormRoom.allCases) { room in
                        Text(room.rawValue).tag(room)
                    }
                }
                .pickerStyle(.segmented)

                if let err = formsStore.errorMessage, !err.isEmpty {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(err)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.caution)
                    }
                }

                switch activeRoom {
                case .fields:
                    fieldsRoom(for: form)
                case .practice:
                    practiceRoom(for: form)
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

    private func headerSection(for form: CourtFormItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(form.title)
                        .font(ChambersEditorialTheme.caseTitleFont)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(2)

                    Text("\(form.pageCount) \(form.pageCount == 1 ? "page" : "pages") · \(form.fields.count) interactive \(form.fields.count == 1 ? "field" : "fields")")
                        .font(ScholarType.caption.monospacedDigit())
                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                }
                Spacer()
                Menu {
                    ForEach(formsStore.forms) { item in
                        Button {
                            formsStore.selectedFormId = item.id
                        } label: {
                            if item.id == form.id {
                                Label(item.title, systemImage: "checkmark")
                            } else {
                                Text(item.title)
                            }
                        }
                    }
                    Divider()
                    Button {
                        store.showCourtFormSearchSheet = true
                    } label: {
                        Label("Pull Court Form", systemImage: "doc.plaintext")
                    }
                    Button {
                        store.showCourtFormFileImporter = true
                    } label: {
                        Label("Import PDF", systemImage: "doc.badge.plus")
                    }
                    Divider()
                    Button(role: .destructive) {
                        formsStore.delete(form)
                    } label: {
                        Label("Remove Form", systemImage: "trash")
                    }
                } label: {
                    Label("Forms", systemImage: "chevron.up.chevron.down")
                        .font(ScholarType.caption.weight(.semibold))
                        .foregroundStyle(themeAccent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .chambersGlassAction(tint: themeAccent)
                }
            }

            Divider().overlay(ChambersEditorialTheme.hairline)
        }
    }

    // MARK: - Room 1: Form Fields

    @ViewBuilder
    private func fieldsRoom(for form: CourtFormItem) -> some View {
        if form.fields.isEmpty {
            ScholarCard(padding: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("No fillable form widgets detected in this PDF.")
                        .font(ScholarType.cardHeading)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    Text("You can read every page on the left, export the clean PDF anytime, or switch to Study & Q&A to discuss this form with Earl Grey.")
                        .font(ScholarType.subhead)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineSpacing(3)
                }
            }
        } else {
            ForEach(form.fields) { field in
                ScholarCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(field.displayLabel)
                                .font(ScholarType.subhead.weight(.semibold))
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                            Spacer()
                            Button("p. \(field.page)") {
                                targetPageIndex = max(0, field.page - 1)
                                #if os(iOS)
                                if horizontalSizeClass == .compact {
                                    compactPane = .preview
                                }
                                #endif
                            }
                            .font(ChambersEditorialTheme.citationFont)
                            .foregroundStyle(themeAccent)
                            .buttonStyle(.plain)
                        }

                        switch field.kind {
                        case .checkbox:
                            Toggle(
                                "Checked",
                                isOn: Binding(
                                    get: { form.boolValues[field.name] ?? false },
                                    set: { newVal in
                                        var updated = form
                                        updated.boolValues[field.name] = newVal
                                        updated.updatedAt = Date()
                                        formsStore.save(updated)
                                        refreshExportURL()
                                    }
                                )
                            )
                            .font(ScholarType.caption)
                            .tint(themeAccent)

                        case .choice:
                            if !field.options.isEmpty {
                                Picker(
                                    field.displayLabel,
                                    selection: Binding(
                                        get: { form.textValues[field.name] ?? "" },
                                        set: { newVal in
                                            var updated = form
                                            updated.textValues[field.name] = newVal
                                            updated.updatedAt = Date()
                                            formsStore.save(updated)
                                            refreshExportURL()
                                        }
                                    )
                                ) {
                                    Text("Select…").tag("")
                                    ForEach(field.options, id: \.self) { opt in
                                        Text(opt).tag(opt)
                                    }
                                }
                                .pickerStyle(.menu)
                                .tint(themeAccent)
                            } else {
                                textFieldInput(for: field, in: form)
                            }

                        case .text:
                            textFieldInput(for: field, in: form)
                        }
                    }
                }
            }
        }
    }

    private func textFieldInput(for field: CourtFormField, in form: CourtFormItem) -> some View {
        TextField(
            "Enter \(field.displayLabel)...",
            text: Binding(
                get: { form.textValues[field.name] ?? "" },
                set: { newVal in
                    var updated = form
                    let capped = field.maximumLength > 0 ? String(newVal.prefix(field.maximumLength)) : newVal
                    updated.textValues[field.name] = capped
                    updated.updatedAt = Date()
                    formsStore.save(updated)
                    refreshExportURL()
                }
            ),
            axis: .vertical
        )
        .font(ScholarType.body)
        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
        .lineLimit(1...4)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .chambersGlassWell(cornerRadius: 12)
    }

    // MARK: - Room 2: Practice & Q&A

    private func practiceRoom(for form: CourtFormItem) -> some View {
        let isStrict = form.resolvedPolicyMode == .strictNoAI || store.workspacePolicy == .strictNoAI

        return VStack(alignment: .leading, spacing: 14) {
            ScholarCard(padding: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    ChambersGlassContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                Task { await store.generateFormClassroomDrill(formId: form.id) }
                            } label: {
                                HStack(spacing: 6) {
                                    if formsStore.isGeneratingDrill {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "graduationcap.fill")
                                    }
                                    Text(formsStore.isGeneratingDrill ? "Building..." : (form.practiceQuestions.isEmpty ? "Scenario Questions" : "New Scenario"))
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                }
                                .font(ScholarType.caption.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .chambersGlassAction(prominent: true, tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(formsStore.isGeneratingDrill || isStrict || !store.hasConfiguredRemoteHost)

                            Button {
                                Task {
                                    await store.askEarlGreyAboutForm(
                                        formId: form.id,
                                        customPrompt: "Walk me through what this form is used for, who files it, what key facts or attachments are required, and common mistakes students miss."
                                    )
                                }
                            } label: {
                                Text("Explain Form")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(themeAccent)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .chambersGlassAction(tint: themeAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(formsStore.isAskingEarlGrey || isStrict || !store.hasConfiguredRemoteHost)

                            Spacer()
                        }
                    }

                    if isStrict {
                        Text("AI coaching is paused under Strict No AI mode.")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.caution)
                    } else if !store.hasConfiguredRemoteHost {
                        Text("Connect Earl Grey in Settings to examine or discuss this form.")
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    }
                }
            }

            if let scenario = form.scenarioSummary, !scenario.isEmpty {
                ScholarCard(accentBorder: themeAccent.opacity(0.35), padding: 15) {
                    VStack(alignment: .leading, spacing: 6) {
                        ScholarEyebrow(text: "Procedural Scenario")
                        ChambersProseView(text: scenario)
                    }
                }
            }

            ForEach(Array(form.practiceQuestions.enumerated()), id: \.element.id) { idx, q in
                practiceQuestionCard(q, index: idx, in: form, isStrict: isStrict)
            }

            // Conversational Q&A Messages on this Form
            ForEach(form.messages) { msg in
                ScholarCard(accentBorder: msg.isUser ? themeAccent.opacity(0.32) : themeAccent.opacity(0.20), padding: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(msg.isUser ? "You" : "Earl Grey")
                            .font(msg.isUser ? ScholarType.caption.weight(.semibold) : ScholarType.cardHeading)
                            .foregroundStyle(msg.isUser ? themeAccent : ChambersEditorialTheme.inkPrimary)
                        if msg.isUser {
                            Text(msg.text)
                                .font(ScholarType.body)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        } else {
                            ChambersProseView(text: msg.text)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            ScholarCard(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    TextField("Ask Earl Grey about any section or field on this form...", text: $formsStore.activePrompt, axis: .vertical)
                        .font(ScholarType.body)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(1...4)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .chambersGlassWell(cornerRadius: 12)

                    HStack {
                        if formsStore.isAskingEarlGrey {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Reviewing form…")
                                    .font(ScholarType.caption)
                                    .foregroundStyle(themeAccent)
                            }
                        }
                        Spacer()
                        Button {
                            chambersDismissKeyboard()
                            Task { await store.askEarlGreyAboutForm(formId: form.id) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up")
                                    .font(.caption.weight(.bold))
                                Text("Send")
                                    .font(ScholarType.subhead.weight(.semibold))
                            }
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .chambersGlassAction(prominent: true, tint: themeAccent)
                        }
                        .buttonStyle(.plain)
                        .disabled(
                            formsStore.isAskingEarlGrey
                            || isStrict
                            || !store.hasConfiguredRemoteHost
                            || formsStore.activePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        )
                    }
                }
            }
        }
    }

    private func practiceQuestionCard(
        _ question: CourtFormPracticeQuestion,
        index: Int,
        in form: CourtFormItem,
        isStrict: Bool
    ) -> some View {
        let answerBinding = Binding<String>(
            get: {
                formsStore.forms.first(where: { $0.id == form.id })?
                    .practiceQuestions.first(where: { $0.id == question.id })?.studentAnswer ?? ""
            },
            set: { newVal in
                guard var updated = formsStore.forms.first(where: { $0.id == form.id }),
                      let qIdx = updated.practiceQuestions.firstIndex(where: { $0.id == question.id }) else { return }
                updated.practiceQuestions[qIdx].studentAnswer = newVal
                updated.updatedAt = Date()
                formsStore.save(updated)
            }
        )
        let isEvaluating = formsStore.evaluatingQuestionId == question.id

        return ScholarCard(padding: 15) {
            VStack(alignment: .leading, spacing: 10) {
                ScholarPill(text: "Q\(index + 1) · \(question.focusArea)", tint: themeAccent)

                Text(question.prompt)
                    .font(ScholarType.cardHeading)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineSpacing(3)

                TextField("Draft your response...", text: answerBinding, axis: .vertical)
                    .font(ScholarType.body)
                    .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                    .lineLimit(2...5)
                    .padding(10)
                    .chambersGlassWell(cornerRadius: 12)

                HStack {
                    Spacer()
                    Button {
                        chambersDismissKeyboard()
                        Task { await store.evaluateFormPracticeAnswer(formId: form.id, questionId: question.id) }
                    } label: {
                        HStack(spacing: 6) {
                            if isEvaluating { ProgressView().controlSize(.small) }
                            Text(isEvaluating ? "Checking..." : "Check Answer")
                        }
                        .font(ScholarType.caption.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7)
                        .chambersGlassAction(prominent: true, tint: themeAccent)
                    }
                    .buttonStyle(.plain)
                    .disabled(
                        isEvaluating
                        || formsStore.evaluatingQuestionId != nil
                        || isStrict
                        || !store.hasConfiguredRemoteHost
                        || answerBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }

                if let critique = question.earlGreyCritique, !critique.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ScholarEyebrow(text: "Earl Grey's Feedback")
                        ChambersProseView(text: critique)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .chambersGlassWell(cornerRadius: 12, tint: themeAccent)
                }
            }
        }
    }
}

// MARK: - Live Filled Court Form PDF Viewer

#if canImport(PDFKit)
#if os(iOS)
private struct CourtFormPDFViewer: UIViewRepresentable {
    let sourceURL: URL
    let textValues: [String: String]
    let boolValues: [String: Bool]
    let targetPageIndex: Int?
    let refreshToken: UUID

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        applyDocument(to: view, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        if context.coordinator.lastRefreshToken != refreshToken || context.coordinator.lastSourceURL != sourceURL {
            applyDocument(to: pdfView, coordinator: context.coordinator)
        }
        if let targetPageIndex,
           context.coordinator.lastTargetPage != targetPageIndex,
           let page = pdfView.document?.page(at: targetPageIndex) {
            context.coordinator.lastTargetPage = targetPageIndex
            pdfView.go(to: page)
        }
    }

    private func applyDocument(to pdfView: PDFView, coordinator: Coordinator) {
        coordinator.lastSourceURL = sourceURL
        coordinator.lastRefreshToken = refreshToken
        guard let doc = PDFDocument(url: sourceURL) else { return }
        applyValues(to: doc, textValues: textValues, boolValues: boolValues)
        pdfView.document = doc
    }

    final class Coordinator {
        var lastSourceURL: URL?
        var lastRefreshToken: UUID?
        var lastTargetPage: Int?
    }
}
#elseif os(macOS)
private struct CourtFormPDFViewer: NSViewRepresentable {
    let sourceURL: URL
    let textValues: [String: String]
    let boolValues: [String: Bool]
    let targetPageIndex: Int?
    let refreshToken: UUID

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        applyDocument(to: view, coordinator: context.coordinator)
        return view
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        if context.coordinator.lastRefreshToken != refreshToken || context.coordinator.lastSourceURL != sourceURL {
            applyDocument(to: pdfView, coordinator: context.coordinator)
        }
        if let targetPageIndex,
           context.coordinator.lastTargetPage != targetPageIndex,
           let page = pdfView.document?.page(at: targetPageIndex) {
            context.coordinator.lastTargetPage = targetPageIndex
            pdfView.go(to: page)
        }
    }

    private func applyDocument(to pdfView: PDFView, coordinator: Coordinator) {
        coordinator.lastSourceURL = sourceURL
        coordinator.lastRefreshToken = refreshToken
        guard let doc = PDFDocument(url: sourceURL) else { return }
        applyValues(to: doc, textValues: textValues, boolValues: boolValues)
        pdfView.document = doc
    }

    final class Coordinator {
        var lastSourceURL: URL?
        var lastRefreshToken: UUID?
        var lastTargetPage: Int?
    }
}
#endif

private func applyValues(to doc: PDFDocument, textValues: [String: String], boolValues: [String: Bool]) {
    for idx in 0..<doc.pageCount {
        guard let page = doc.page(at: idx) else { continue }
        for ann in page.annotations {
            guard let name = ann.fieldName, !name.isEmpty, !ann.isReadOnly else { continue }
            switch ann.widgetFieldType {
            case .text, .choice:
                if let val = textValues[name], !val.isEmpty {
                    ann.widgetStringValue = val
                }
            case .button:
                if let isOn = boolValues[name] {
                    ann.buttonWidgetState = isOn ? .onState : .offState
                }
            default:
                break
            }
        }
    }
}
#endif

// MARK: - Searchable Illinois Court Forms Archive Catalog View

public struct CourtFormsArchiveCatalogView: View {
    @ObservedObject var formsStore: CourtFormsPracticeStore
    let onOpenForm: () -> Void

    @Environment(\.chambersBackdropStyle) private var backdropStyle
    @State private var searchQuery: String = ""
    @State private var selectedCategory: String = "All"
    @State private var fillableOnly: Bool = false
    @State private var includeAllLanguages: Bool = false

    private static let categories = [
        "All",
        "Circuit Court",
        "Appellate Court",
        "Supreme Court",
        "Rules & General",
        "Standardized Forms"
    ]

    public init(formsStore: CourtFormsPracticeStore, onOpenForm: @escaping () -> Void) {
        self.formsStore = formsStore
        self.onOpenForm = onOpenForm
    }

    private var themeAccent: Color { backdropStyle.themeAccent }

    private var filteredEntries: [IllinoisFormCatalogEntry] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return formsStore.catalogEntries.filter { entry in
            if !includeAllLanguages && !entry.isEnglishOrPrimary {
                return false
            }
            if selectedCategory != "All" && entry.category != selectedCategory {
                return false
            }
            if fillableOnly && !entry.isFillable {
                return false
            }
            guard !q.isEmpty else { return true }
            return entry.title.lowercased().contains(q)
                || entry.section.lowercased().contains(q)
                || entry.category.lowercased().contains(q)
        }
    }

    private var isSSDConnected: Bool {
        CourtFormsPracticeStore.activeLocalArchiveRoot != nil
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScholarCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            ScholarEyebrow(text: "Illinois Court Forms Archive")
                            Spacer()
                            if isSSDConnected {
                                ScholarPill(text: "SSD Connected", tint: ChambersEditorialTheme.verified)
                            }
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                            TextField("Search title, form area, or court...", text: $searchQuery)
                                .font(ScholarType.body)
                                .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                                .autocorrectionDisabled()
                            if !searchQuery.isEmpty {
                                Button {
                                    searchQuery = ""
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .chambersGlassWell(cornerRadius: 12)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(Self.categories, id: \.self) { category in
                                    let active = selectedCategory == category
                                    Button {
                                        selectedCategory = category
                                    } label: {
                                        Text(category)
                                            .font(ScholarType.caption.weight(.semibold))
                                            .foregroundStyle(active ? Color.white : ChambersEditorialTheme.inkSecondary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .chambersGlassAction(prominent: active, tint: active ? themeAccent : nil)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                fillableOnly.toggle()
                            } label: {
                                Label("Fillable", systemImage: fillableOnly ? "checkmark.square.fill" : "square")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(fillableOnly ? themeAccent : ChambersEditorialTheme.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .chambersGlassAction(tint: fillableOnly ? themeAccent : nil)
                            }
                            .buttonStyle(.plain)

                            Button {
                                includeAllLanguages.toggle()
                            } label: {
                                Text(includeAllLanguages ? "All Languages" : "English")
                                    .font(ScholarType.caption.weight(.semibold))
                                    .foregroundStyle(includeAllLanguages ? themeAccent : ChambersEditorialTheme.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .chambersGlassAction(tint: includeAllLanguages ? themeAccent : nil)
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            Text("\(filteredEntries.count) \(filteredEntries.count == 1 ? "form" : "forms")")
                                .font(ScholarType.caption.monospacedDigit())
                                .foregroundStyle(ChambersEditorialTheme.inkTertiary)
                        }
                    }
                }

                if let err = formsStore.errorMessage, !err.isEmpty {
                    ScholarCard(accentBorder: ChambersEditorialTheme.caution, padding: 12) {
                        Text(err)
                            .font(ScholarType.caption)
                            .foregroundStyle(ChambersEditorialTheme.caution)
                    }
                }

                if filteredEntries.isEmpty {
                    ScholarCard(padding: 18) {
                        Text(formsStore.catalogEntries.isEmpty
                             ? "Catalog index unavailable. Use From Files or Web / Federal above."
                             : "No Illinois forms match \"\(searchQuery)\".")
                            .font(ScholarType.subhead)
                            .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredEntries) { entry in
                            catalogRow(entry)
                        }
                    }
                }
            }
            .padding(16)
        }
        .chambersInteractiveScroll()
    }

    private func catalogRow(_ entry: IllinoisFormCatalogEntry) -> some View {
        let alreadyOpen = formsStore.forms.contains(where: { $0.sourceURL == entry.documentURL })
        let isLoading = formsStore.importingCatalogEntryId == entry.id
        let hasLocalCopy = formsStore.resolvedLocalSSDURL(for: entry) != nil

        return ScholarCard(accentBorder: alreadyOpen ? themeAccent.opacity(0.35) : nil, padding: 14, interactive: true) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(entry.title)
                        .font(ScholarType.cardHeading)
                        .foregroundStyle(ChambersEditorialTheme.inkPrimary)
                        .lineLimit(2)

                    Text("\(entry.category) · \(entry.section)")
                        .font(ScholarType.caption)
                        .foregroundStyle(ChambersEditorialTheme.inkSecondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        if entry.pages > 0 {
                            ScholarPill(
                                text: "\(entry.pages) \(entry.pages == 1 ? "p." : "pp.")",
                                tint: ChambersEditorialTheme.inkSecondary
                            )
                        }
                        if entry.isFillable {
                            ScholarPill(
                                text: entry.fieldCount > 0 ? "Fillable (\(entry.fieldCount))" : "Fillable",
                                tint: themeAccent
                            )
                        }
                        if !entry.language.isEmpty {
                            ScholarPill(text: entry.language, tint: ChambersEditorialTheme.inkSecondary)
                        }
                        if hasLocalCopy {
                            ScholarPill(text: "On SSD", tint: ChambersEditorialTheme.verified)
                        }
                    }
                }

                Spacer(minLength: 8)

                Button {
                    Task {
                        do {
                            _ = try await formsStore.importCatalogEntry(entry)
                            onOpenForm()
                        } catch {
                            formsStore.errorMessage = error.localizedDescription
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: alreadyOpen ? "checkmark.circle.fill" : "arrow.down.doc")
                                .font(.caption.weight(.semibold))
                        }
                        Text(isLoading ? "Opening" : (alreadyOpen ? "Open" : "Load"))
                            .font(ScholarType.caption.weight(.semibold))
                    }
                    .foregroundStyle(alreadyOpen ? themeAccent : Color.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .chambersGlassAction(prominent: !alreadyOpen, tint: themeAccent)
                }
                .buttonStyle(.plain)
                .disabled(formsStore.importingCatalogEntryId != nil)
            }
        }
    }
}
#endif
