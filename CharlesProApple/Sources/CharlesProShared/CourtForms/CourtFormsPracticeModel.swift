import CryptoKit
import Foundation
#if canImport(PDFKit)
import PDFKit
#endif

// MARK: - Court Forms Models, Archive Catalog & Persistence
// Keeps original downloaded/imported form PDFs unmodified, introspects AcroForm
// widgets cleanly, exports pristine filled PDFs with zero extra markings, and
// pairs each form with Earl Grey legal research & Q&A.

public struct IllinoisFormCatalogPack: Codable, Sendable {
    public let version: Int
    public let source: String
    public let entries: [IllinoisFormCatalogEntry]
}

public struct IllinoisFormCatalogEntry: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let category: String
    public let section: String
    public let language: String
    public let documentURL: String
    public let localPath: String?
    public let pages: Int
    public let fieldCount: Int
    public let isFillable: Bool

    public var isEnglishOrPrimary: Bool {
        language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || language.caseInsensitiveCompare("English") == .orderedSame
    }
}

public enum CourtFormFieldKind: String, Codable, Sendable {
    case text
    case checkbox
    case choice
}

public struct CourtFormField: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public let name: String
    public let page: Int
    public let kind: CourtFormFieldKind
    public let maximumLength: Int
    public let options: [String]
    public let defaultOnState: String?

    public init(
        name: String,
        page: Int,
        kind: CourtFormFieldKind,
        maximumLength: Int = 0,
        options: [String] = [],
        defaultOnState: String? = nil
    ) {
        self.name = name
        self.page = page
        self.kind = kind
        self.maximumLength = maximumLength
        self.options = options
        self.defaultOnState = defaultOnState
    }

    public var displayLabel: String {
        var cleaned = name
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { cleaned = name }
        return cleaned
    }
}

public struct CourtFormPracticeQuestion: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var focusArea: String
    public var prompt: String
    public var studentAnswer: String
    public var earlGreyCritique: String?

    public init(
        id: UUID = UUID(),
        focusArea: String,
        prompt: String,
        studentAnswer: String = "",
        earlGreyCritique: String? = nil
    ) {
        self.id = id
        self.focusArea = focusArea
        self.prompt = prompt
        self.studentAnswer = studentAnswer
        self.earlGreyCritique = earlGreyCritique
    }
}

public struct CourtFormMessage: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let isUser: Bool
    public var text: String
    public let timestamp: Date

    public init(id: UUID = UUID(), isUser: Bool, text: String, timestamp: Date = Date()) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.timestamp = timestamp
    }
}

public struct CourtFormItem: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public let sourceFilename: String
    public let sha256: String
    public let pageCount: Int
    public let sourceURL: String?
    public var policyMode: String?
    public var fields: [CourtFormField]
    public var textValues: [String: String]
    public var boolValues: [String: Bool]
    public var scenarioSummary: String?
    public var practiceQuestions: [CourtFormPracticeQuestion]
    public var messages: [CourtFormMessage]
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        title: String,
        sourceFilename: String,
        sha256: String,
        pageCount: Int,
        sourceURL: String? = nil,
        policyMode: String? = nil,
        fields: [CourtFormField] = [],
        textValues: [String: String] = [:],
        boolValues: [String: Bool] = [:],
        scenarioSummary: String? = nil,
        practiceQuestions: [CourtFormPracticeQuestion] = [],
        messages: [CourtFormMessage] = [],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.sourceFilename = sourceFilename
        self.sha256 = sha256
        self.pageCount = pageCount
        self.sourceURL = sourceURL
        self.policyMode = policyMode
        self.fields = fields
        self.textValues = textValues
        self.boolValues = boolValues
        self.scenarioSummary = scenarioSummary
        self.practiceQuestions = practiceQuestions
        self.messages = messages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var hasEdits: Bool {
        textValues.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            || boolValues.values.contains(true)
    }

    public var resolvedPolicyMode: CoursePolicyMode {
        CoursePolicyMode.parse(policyMode, fallback: .studyOnly)
    }
}

@MainActor
public final class CourtFormsPracticeStore: ObservableObject {
    @Published public var forms: [CourtFormItem] = []
    @Published public var selectedFormId: UUID?
    @Published public var activePrompt: String = ""
    @Published public var isAskingEarlGrey: Bool = false
    @Published public var isGeneratingDrill: Bool = false
    @Published public var evaluatingQuestionId: UUID?
    @Published public var importingCatalogEntryId: String?
    @Published public var errorMessage: String?

    public let catalogEntries: [IllinoisFormCatalogEntry]

    private let baseDirectory: URL
    private let indexURL: URL
    private let maxFileBytes = 30_000_000

    public static let candidateArchiveRoots: [String] = [
        "/Volumes/StudyArchive/Illinois_Court_Forms_Archive",
        "/Volumes/Drive 1 2026/Illinois_Court_Forms_Archive"
    ]

    public static var activeLocalArchiveRoot: URL? {
        let fm = FileManager.default
        for path in candidateArchiveRoots {
            let candidate = URL(fileURLWithPath: path, isDirectory: true)
            if fm.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    public static func loadBundledIllinoisCatalog() -> [IllinoisFormCatalogEntry] {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let url = bundle.url(forResource: "illinois_court_forms_catalog_v1", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let pack = try? JSONDecoder().decode(IllinoisFormCatalogPack.self, from: data) else {
            return []
        }
        return pack.entries
    }

    public init(baseDirectory: URL? = nil, catalogEntries: [IllinoisFormCatalogEntry]? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.baseDirectory = docs.appendingPathComponent("CharlesProSessions/CourtForms", isDirectory: true)
        }
        self.indexURL = self.baseDirectory.appendingPathComponent("court_forms_v1.json")
        self.catalogEntries = catalogEntries ?? Self.loadBundledIllinoisCatalog()
        load()
    }

    public var selectedForm: CourtFormItem? {
        forms.first(where: { $0.id == selectedFormId })
    }

    public func load() {
        guard let data = try? Data(contentsOf: indexURL) else {
            forms = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([CourtFormItem].self, from: data) {
            forms = decoded.sorted { $0.updatedAt > $1.updatedAt }
            if selectedFormId == nil {
                selectedFormId = forms.first?.id
            }
        }
    }

    public func save(_ form: CourtFormItem) {
        if let idx = forms.firstIndex(where: { $0.id == form.id }) {
            forms[idx] = form
        } else {
            forms.insert(form, at: 0)
        }
        forms.sort { $0.updatedAt > $1.updatedAt }
        persistIndex()
    }

    public func delete(_ form: CourtFormItem) {
        let src = sourcePDFURL(for: form)
        let out = workingPDFURL(for: form)
        try? FileManager.default.removeItem(at: src)
        try? FileManager.default.removeItem(at: out)
        forms.removeAll { $0.id == form.id }
        if selectedFormId == form.id {
            selectedFormId = forms.first?.id
        }
        persistIndex()
    }

    public func importFormPDF(from url: URL) throws -> CourtFormItem {
        let scope = url.startAccessingSecurityScopedResource()
        defer { if scope { url.stopAccessingSecurityScopedResource() } }
        let bytes = try Data(contentsOf: url)
        let title = url.deletingPathExtension().lastPathComponent
        return try importFormPDFData(bytes, title: title, sourceURL: nil)
    }

    public func importFormPDFData(_ data: Data, title: String, sourceURL: String?) throws -> CourtFormItem {
        guard data.count > 8, data.count <= maxFileBytes else {
            throw NSError(domain: "CourtForms", code: 1, userInfo: [NSLocalizedDescriptionKey: "Choose a readable PDF under 30 MB."])
        }
        #if canImport(PDFKit)
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw NSError(domain: "CourtForms", code: 2, userInfo: [NSLocalizedDescriptionKey: "That file could not be opened as a PDF."])
        }
        let pageCount = document.pageCount
        let fields = Self.extractFields(from: document)
        #else
        let pageCount = 1
        let fields: [CourtFormField] = []
        #endif

        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        let id = UUID()
        let filename = "source_\(id.uuidString).pdf"
        let dest = baseDirectory.appendingPathComponent(filename)
        try data.write(to: dest, options: .atomic)

        let cleanTitle = title
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let item = CourtFormItem(
            id: id,
            title: cleanTitle.isEmpty ? "Court Form" : String(cleanTitle.prefix(160)),
            sourceFilename: filename,
            sha256: digest,
            pageCount: pageCount,
            sourceURL: sourceURL,
            fields: fields
        )
        forms.insert(item, at: 0)
        selectedFormId = item.id
        persistIndex()
        errorMessage = nil
        return item
    }

    public func resolvedLocalSSDURL(for entry: IllinoisFormCatalogEntry) -> URL? {
        guard let rel = entry.localPath?.trimmingCharacters(in: .whitespacesAndNewlines), !rel.isEmpty else {
            return nil
        }
        let fm = FileManager.default
        for rootPath in Self.candidateArchiveRoots {
            let candidate = URL(fileURLWithPath: rootPath, isDirectory: true).appendingPathComponent(rel)
            if fm.isReadableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    public func importCatalogEntry(_ entry: IllinoisFormCatalogEntry) async throws -> CourtFormItem {
        // Re-select immediately if already imported from the same source URL.
        if let existing = forms.first(where: { $0.sourceURL == entry.documentURL }) {
            selectedFormId = existing.id
            return existing
        }

        importingCatalogEntryId = entry.id
        errorMessage = nil
        defer { importingCatalogEntryId = nil }

        // 1. Instant local read from attached StudyArchive / Drive 1 2026 SSD when available
        if let ssdURL = resolvedLocalSSDURL(for: entry),
           let localBytes = try? Data(contentsOf: ssdURL),
           localBytes.count > 8 {
            return try importFormPDFData(localBytes, title: entry.title, sourceURL: entry.documentURL)
        }

        // 2. Direct official PDF fetch without routing through web HTML pages
        guard let remoteURL = URL(string: entry.documentURL),
              remoteURL.scheme?.lowercased() == "https" else {
            throw NSError(
                domain: "CourtForms",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Invalid court form PDF link."]
            )
        }

        let (data, response) = try await URLSession.shared.data(from: remoteURL)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw NSError(
                domain: "CourtForms",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "Could not download \(entry.title) (HTTP \(http.statusCode)). Connect your archive drive or import from Files."]
            )
        }
        return try importFormPDFData(data, title: entry.title, sourceURL: entry.documentURL)
    }

    public func sourcePDFURL(for form: CourtFormItem) -> URL {
        baseDirectory.appendingPathComponent(form.sourceFilename)
    }

    public func workingPDFURL(for form: CourtFormItem) -> URL {
        let safeStem = form.title
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .prefix(6)
            .joined(separator: "_")
        let name = safeStem.isEmpty ? "Court_Form_\(form.id.uuidString.prefix(6)).pdf" : "\(safeStem).pdf"
        return baseDirectory.appendingPathComponent("filled_\(form.id.uuidString.prefix(8))_\(name)")
    }

    /// Writes a clean, unmarked PDF containing any entered field values (or returns the clean original).
    public func prepareCleanExportPDF(for form: CourtFormItem) -> URL {
        let source = sourcePDFURL(for: form)
        guard form.hasEdits else { return source }
        #if canImport(PDFKit)
        guard let doc = PDFDocument(url: source) else { return source }
        for pageIndex in 0..<doc.pageCount {
            guard let page = doc.page(at: pageIndex) else { continue }
            for annotation in page.annotations {
                guard let name = annotation.fieldName, !name.isEmpty, !annotation.isReadOnly else { continue }
                switch annotation.widgetFieldType {
                case .text:
                    if let val = form.textValues[name], !val.isEmpty {
                        annotation.widgetStringValue = val
                    }
                case .choice:
                    if let val = form.textValues[name], !val.isEmpty {
                        annotation.widgetStringValue = val
                    }
                case .button:
                    if let checked = form.boolValues[name] {
                        annotation.buttonWidgetState = checked ? .onState : .offState
                    }
                default:
                    break
                }
            }
        }
        let dest = workingPDFURL(for: form)
        try? FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        if doc.write(to: dest) {
            return dest
        }
        #endif
        return source
    }

    public func clearAllFields(for formId: UUID) {
        guard var form = forms.first(where: { $0.id == formId }) else { return }
        form.textValues.removeAll()
        form.boolValues.removeAll()
        form.updatedAt = Date()
        save(form)
        try? FileManager.default.removeItem(at: workingPDFURL(for: form))
    }

    public func extractFormTextSummary(for form: CourtFormItem, maxCharacters: Int = 12_000) -> String {
        #if canImport(PDFKit)
        let url = sourcePDFURL(for: form)
        guard let doc = PDFDocument(url: url) else { return "" }
        var out: [String] = []
        var total = 0
        for idx in 0..<doc.pageCount {
            guard let pageText = doc.page(at: idx)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !pageText.isEmpty else { continue }
            let block = "[Page \(idx + 1)]\n\(pageText)"
            if total + block.count > maxCharacters {
                let remaining = max(0, maxCharacters - total)
                if remaining > 120 {
                    out.append(String(block.prefix(remaining)))
                }
                break
            }
            out.append(block)
            total += block.count
        }
        return out.joined(separator: "\n\n")
        #else
        return ""
        #endif
    }

    #if canImport(PDFKit)
    public static func extractFields(from document: PDFDocument) -> [CourtFormField] {
        var seen: Set<String> = []
        var result: [CourtFormField] = []
        for idx in 0..<document.pageCount {
            guard let page = document.page(at: idx) else { continue }
            for ann in page.annotations {
                guard let name = ann.fieldName?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty,
                      !ann.isReadOnly,
                      !ann.isPasswordField,
                      seen.insert(name).inserted else { continue }

                let kind: CourtFormFieldKind
                switch ann.widgetFieldType {
                case .button:
                    kind = .checkbox
                case .choice:
                    kind = .choice
                default:
                    kind = .text
                }
                let choices = ann.choices ?? []
                result.append(
                    CourtFormField(
                        name: name,
                        page: idx + 1,
                        kind: kind,
                        maximumLength: ann.maximumLength,
                        options: choices,
                        defaultOnState: ann.buttonWidgetStateString
                    )
                )
            }
        }
        return result
    }
    #endif

    // MARK: - Earl Grey Form Analysis & Q&A Parsing

    public static func parseDrillResponse(from raw: String) -> (scenario: String?, questions: [CourtFormPracticeQuestion]) {
        var cleaned = raw.replacingOccurrences(of: #"<think>[\s\S]*?</think>"#, with: "", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "```json", with: "").replacingOccurrences(of: "```", with: "")
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              start < end,
              let data = String(cleaned[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (nil, [])
        }
        let scenario = (obj["scenario"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = obj["questions"] as? [[String: Any]] ?? []
        let questions: [CourtFormPracticeQuestion] = rows.compactMap { row in
            let prompt = (row["prompt"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !prompt.isEmpty else { return nil }
            let focus = (row["focus_area"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Procedure"
            return CourtFormPracticeQuestion(focusArea: focus, prompt: prompt)
        }
        return (scenario?.isEmpty == true ? nil : scenario, questions)
    }

    private func persistIndex() {
        do {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(forms)
            try data.write(to: indexURL, options: .atomic)
        } catch {
            errorMessage = "Could not save court forms: \(error.localizedDescription)"
        }
    }
}
