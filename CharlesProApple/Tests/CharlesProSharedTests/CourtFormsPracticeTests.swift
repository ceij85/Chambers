import CharlesProShared
import Foundation
import PDFKit
import Testing

@Suite("Court Forms Practice & Theme Spaces")
struct CourtFormsPracticeTests {

    @MainActor
    private func makeAcroFormPDFData() throws -> Data {
        let document = PDFDocument()
        #if canImport(AppKit)
        let pageBounds = NSRect(x: 0, y: 0, width: 612, height: 792)
        #else
        let pageBounds = CGRect(x: 0, y: 0, width: 612, height: 792)
        #endif

        let page = PDFPage()
        page.setBounds(pageBounds, for: .mediaBox)

        let textWidget = PDFAnnotation(
            bounds: CGRect(x: 72, y: 650, width: 240, height: 24),
            forType: .widget,
            withProperties: nil
        )
        textWidget.widgetFieldType = .text
        textWidget.fieldName = "PetitionerName"

        let checkWidget = PDFAnnotation(
            bounds: CGRect(x: 72, y: 600, width: 18, height: 18),
            forType: .widget,
            withProperties: nil
        )
        checkWidget.widgetFieldType = .button
        checkWidget.widgetControlType = .checkBoxControl
        checkWidget.fieldName = "EmergencyMotionCheck"

        page.addAnnotation(textWidget)
        page.addAnnotation(checkWidget)
        document.insert(page, at: 0)

        return try #require(document.dataRepresentation())
    }

    @Test("Imports AcroForm PDF, updates fields, and exports clean unmarked PDF")
    @MainActor
    func acroFormRoundTripAndCleanExport() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ChambersCourtFormsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let store = CourtFormsPracticeStore(baseDirectory: tempRoot)
        let sampleData = try makeAcroFormPDFData()

        var imported = try store.importFormPDFData(
            sampleData,
            title: "Illinois Fee Waiver Application",
            sourceURL: "https://www.illinoiscourts.gov/sample.pdf"
        )

        #expect(imported.fields.count == 2)
        let textField = try #require(imported.fields.first { $0.name == "PetitionerName" })
        let checkField = try #require(imported.fields.first { $0.name == "EmergencyMotionCheck" })
        #expect(textField.kind == .text)
        #expect(checkField.kind == .checkbox)

        imported.textValues[textField.name] = "Jordan Alvarez"
        imported.boolValues[checkField.name] = true
        store.save(imported)

        let exportURL = store.prepareCleanExportPDF(for: imported)
        let exportedDoc = try #require(PDFDocument(url: exportURL))
        let page = try #require(exportedDoc.page(at: 0))
        let isWidget: (PDFAnnotation) -> Bool = { ann in
            let normalizedType = (ann.type ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
            return normalizedType == "widget"
        }
        let widgets = page.annotations.filter(isWidget)
        let nonWidgets = page.annotations.filter { !isWidget($0) }

        #expect(widgets.count == 2)
        #expect(nonWidgets.isEmpty)

        let exportedText = widgets.first { $0.fieldName == "PetitionerName" }
        let exportedCheck = widgets.first { $0.fieldName == "EmergencyMotionCheck" }
        #expect(exportedText?.widgetStringValue == "Jordan Alvarez")
        #expect(exportedCheck?.buttonWidgetState == .onState)
    }

    @Test("Parses classroom practice drills cleanly from fenced JSON")
    @MainActor
    func parsesClassroomDrillJSON() {
        let payload = """
        ```json
        {
          "scenario": "Maria files an emergency motion to waive filing fees in Cook County Circuit Court.",
          "questions": [
            {
              "prompt": "Why does Paragraph 3 ask about household dependents before monthly income?",
              "focus_area": "Income Threshold",
              "rubricHint": "Statutory poverty threshold scales with household size under 735 ILCS 5/5-105."
            },
            {
              "prompt": "When must the verification block be signed if the applicant is self-represented?"
            }
          ]
        }
        ```
        """

        let parsed = CourtFormsPracticeStore.parseDrillResponse(from: payload)
        #expect(parsed.scenario?.contains("Cook County") == true)
        #expect(parsed.questions.count == 2)
        #expect(parsed.questions[0].focusArea == "Income Threshold")
        #expect(parsed.questions[1].focusArea == "Procedure")
    }

    @Test("Theme spaces preserve both archival papers and three expressive liquid glass backdrops")
    func backdropStylesAndLegacyMigration() {
        #expect(ChambersBackdropStyle.allCases == [
            .cobaltSkyline,
            .emeraldAurora,
            .amethystDusk,
            .darkArchivalPaper,
            .archivalPaper
        ])

        #expect(ChambersBackdropStyle.archivalPaper.isPaperSurface)
        #expect(ChambersBackdropStyle.archivalPaper.prefersLightAppearance)

        #expect(ChambersBackdropStyle.darkArchivalPaper.isPaperSurface)
        #expect(!ChambersBackdropStyle.darkArchivalPaper.prefersLightAppearance)

        #expect(!ChambersBackdropStyle.cobaltSkyline.isPaperSurface)
        #expect(!ChambersBackdropStyle.emeraldAurora.isPaperSurface)
        #expect(!ChambersBackdropStyle.amethystDusk.isPaperSurface)

        #expect(ChambersBackdropStyle.fromStored("Twilight Dusk") == .darkArchivalPaper)
        #expect(ChambersBackdropStyle.fromStored("Obsidian Glass") == .amethystDusk)
        #expect(ChambersBackdropStyle.fromStored("Midnight Ink") == .emeraldAurora)
        #expect(ChambersBackdropStyle.fromStored("Cobalt Skyline") == .cobaltSkyline)
    }

    @Test("Bundled Illinois court forms catalog decodes all sections with valid direct URLs")
    @MainActor
    func bundledIllinoisCatalogLoads() {
        let catalog = CourtFormsPracticeStore.loadBundledIllinoisCatalog()
        #expect(catalog.count > 500)
        #expect(catalog.contains { $0.category == "Circuit Court" })
        #expect(catalog.contains { $0.category == "Appellate Court" })
        #expect(catalog.contains { $0.category == "Supreme Court" })
        #expect(catalog.allSatisfy { !$0.title.isEmpty && $0.documentURL.hasPrefix("https://") })
    }
}
