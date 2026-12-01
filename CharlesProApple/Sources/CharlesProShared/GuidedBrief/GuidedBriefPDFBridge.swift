import SwiftUI
#if canImport(PDFKit)
import PDFKit
#endif

// MARK: - Read-Only Cross-Platform PDFView Bridge + In-Memory Source Anchors
// Uses PDFSelection.selectionsByLine() for accurate multi-line highlights and
// manages Chambers-owned highlight annotations strictly in memory (never mutates
// or re-saves the underlying PDF file on disk).
// Build 4: Added direct 1-tap page jump request support for Sterling verified chunks.

public struct PendingPDFSelection: Equatable, Sendable {
    public let quotedText: String
    public let pageIndex: Int
    public let lineRects: [PDFRectBox]

    public init(quotedText: String, pageIndex: Int, lineRects: [PDFRectBox]) {
        self.quotedText = quotedText
        self.pageIndex = pageIndex
        self.lineRects = lineRects
    }
}

public struct PDFPageJumpRequest: Equatable, Sendable, Identifiable {
    public let id: UUID
    public let pageIndex: Int
    public let highlightQuery: String?

    public init(id: UUID = UUID(), pageIndex: Int, highlightQuery: String? = nil) {
        self.id = id
        self.pageIndex = max(0, pageIndex)
        self.highlightQuery = highlightQuery
    }
}

#if canImport(PDFKit)
private let chambersAnnotationKey = PDFAnnotationKey(rawValue: "ChambersSidecarAnchorID")

@MainActor
public final class ChambersPDFCoordinator: NSObject {
    weak var pdfView: PDFView?
    var loadedURL: URL?
    var lastJumpedAnchorID: UUID?
    var lastJumpedRequestID: UUID?
    var lastRenderedAnchorSignature: [UUID] = []
    var onSelectionChanged: (PendingPDFSelection?) -> Void
    var onPageChanged: (Int) -> Void

    init(
        onSelectionChanged: @escaping (PendingPDFSelection?) -> Void,
        onPageChanged: @escaping (Int) -> Void
    ) {
        self.onSelectionChanged = onSelectionChanged
        self.onPageChanged = onPageChanged
    }

    func attachObservers(to pdfView: PDFView) {
        self.pdfView = pdfView
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleSelectionChanged(_:)),
            name: .PDFViewSelectionChanged,
            object: pdfView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePageChanged(_:)),
            name: .PDFViewPageChanged,
            object: pdfView
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleSelectionChanged(_ notification: Notification) {
        guard let pdfView,
              let selection = pdfView.currentSelection,
              let rawText = selection.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawText.isEmpty,
              let firstPage = selection.pages.first,
              let doc = pdfView.document else {
            onSelectionChanged(nil)
            return
        }

        let pageIndex = doc.index(for: firstPage)
        let lineSelections = selection.selectionsByLine()
        let rects: [PDFRectBox] = lineSelections.compactMap { line in
            guard line.pages.contains(firstPage) else { return nil }
            let bounds = line.bounds(for: firstPage)
            guard !bounds.isEmpty else { return nil }
            return PDFRectBox(cgRect: bounds)
        }

        let finalRects = rects.isEmpty ? [PDFRectBox(cgRect: selection.bounds(for: firstPage))] : rects
        let selectionModel = PendingPDFSelection(
            quotedText: rawText,
            pageIndex: pageIndex,
            lineRects: finalRects
        )
        DispatchQueue.main.async { [weak self] in
            self?.onSelectionChanged(selectionModel)
        }
    }

    @objc private func handlePageChanged(_ notification: Notification) {
        guard let pdfView,
              let page = pdfView.currentPage,
              let doc = pdfView.document else { return }
        let idx = doc.index(for: page)
        DispatchQueue.main.async { [weak self] in
            self?.onPageChanged(idx)
        }
    }

    func syncHighlights(anchors: [SourceAnchor], focusedAnchorID: UUID?) {
        guard let pdfView, let doc = pdfView.document else { return }

        let signature = anchors.map(\.id) + (focusedAnchorID.map { [$0] } ?? [])
        guard signature != lastRenderedAnchorSignature else { return }
        lastRenderedAnchorSignature = signature

        for pageIdx in 0..<doc.pageCount {
            guard let page = doc.page(at: pageIdx) else { continue }
            let owned = page.annotations.filter { $0.value(forAnnotationKey: chambersAnnotationKey) != nil }
            for ann in owned {
                page.removeAnnotation(ann)
            }
        }

        for anchor in anchors {
            guard let page = doc.page(at: anchor.pageIndex) else { continue }
            let isFocused = (anchor.id == focusedAnchorID)
            for box in anchor.lineRects {
                let annotation = PDFAnnotation(bounds: box.cgRect, forType: .highlight, withProperties: nil)
                #if canImport(UIKit)
                annotation.color = isFocused
                    ? UIColor.systemOrange.withAlphaComponent(0.38)
                    : UIColor.systemYellow.withAlphaComponent(0.24)
                #elseif canImport(AppKit)
                annotation.color = isFocused
                    ? NSColor.systemOrange.withAlphaComponent(0.38)
                    : NSColor.systemYellow.withAlphaComponent(0.24)
                #endif
                annotation.contents = nil
                annotation.setValue(anchor.id.uuidString, forAnnotationKey: chambersAnnotationKey)
                page.addAnnotation(annotation)
            }
        }
    }

    func jumpIfNeeded(to anchor: SourceAnchor?) {
        guard let anchor,
              anchor.id != lastJumpedAnchorID,
              let pdfView,
              let doc = pdfView.document,
              let page = doc.page(at: anchor.pageIndex) else { return }
        lastJumpedAnchorID = anchor.id
        if let firstRect = anchor.lineRects.first?.cgRect {
            let dest = PDFDestination(page: page, at: CGPoint(x: firstRect.minX, y: firstRect.maxY + 40))
            pdfView.go(to: dest)
        } else {
            pdfView.go(to: page)
        }
    }

    func jumpIfNeeded(to request: PDFPageJumpRequest?) {
        guard let request,
              request.id != lastJumpedRequestID,
              let pdfView,
              let doc = pdfView.document,
              let page = doc.page(at: min(request.pageIndex, max(0, doc.pageCount - 1))) else { return }
        lastJumpedRequestID = request.id
        if let query = request.highlightQuery?.trimmingCharacters(in: .whitespacesAndNewlines),
           !query.isEmpty {
            let snippet = String(query.prefix(64))
            let matches = doc.findString(snippet, withOptions: .caseInsensitive)
            if let pageMatch = matches.first(where: { $0.pages.contains(page) }) {
                pdfView.setCurrentSelection(pageMatch, animate: true)
                pdfView.go(to: pageMatch)
                return
            }
        }
        pdfView.go(to: page)
    }
}

#if os(iOS)
public struct ReadOnlyPDFReaderView: UIViewRepresentable {
    public let pdfURL: URL
    public let anchors: [SourceAnchor]
    public let focusedAnchor: SourceAnchor?
    public let pageJumpRequest: PDFPageJumpRequest?
    public let onSelectionChanged: (PendingPDFSelection?) -> Void
    public let onPageChanged: (Int) -> Void

    public init(
        pdfURL: URL,
        anchors: [SourceAnchor],
        focusedAnchor: SourceAnchor?,
        pageJumpRequest: PDFPageJumpRequest? = nil,
        onSelectionChanged: @escaping (PendingPDFSelection?) -> Void,
        onPageChanged: @escaping (Int) -> Void
    ) {
        self.pdfURL = pdfURL
        self.anchors = anchors
        self.focusedAnchor = focusedAnchor
        self.pageJumpRequest = pageJumpRequest
        self.onSelectionChanged = onSelectionChanged
        self.onPageChanged = onPageChanged
    }

    public func makeCoordinator() -> ChambersPDFCoordinator {
        ChambersPDFCoordinator(
            onSelectionChanged: onSelectionChanged,
            onPageChanged: onPageChanged
        )
    }

    public func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = .clear
        context.coordinator.attachObservers(to: view)
        if let doc = PDFDocument(url: pdfURL) {
            view.document = doc
            context.coordinator.loadedURL = pdfURL
        }
        return view
    }

    public func updateUIView(_ uiView: PDFView, context: Context) {
        if context.coordinator.loadedURL != pdfURL {
            uiView.document = PDFDocument(url: pdfURL)
            context.coordinator.loadedURL = pdfURL
            context.coordinator.lastRenderedAnchorSignature = []
        }
        context.coordinator.syncHighlights(anchors: anchors, focusedAnchorID: focusedAnchor?.id)
        context.coordinator.jumpIfNeeded(to: focusedAnchor)
        context.coordinator.jumpIfNeeded(to: pageJumpRequest)
    }
}
#elseif os(macOS)
public struct ReadOnlyPDFReaderView: NSViewRepresentable {
    public let pdfURL: URL
    public let anchors: [SourceAnchor]
    public let focusedAnchor: SourceAnchor?
    public let pageJumpRequest: PDFPageJumpRequest?
    public let onSelectionChanged: (PendingPDFSelection?) -> Void
    public let onPageChanged: (Int) -> Void

    public init(
        pdfURL: URL,
        anchors: [SourceAnchor],
        focusedAnchor: SourceAnchor?,
        pageJumpRequest: PDFPageJumpRequest? = nil,
        onSelectionChanged: @escaping (PendingPDFSelection?) -> Void,
        onPageChanged: @escaping (Int) -> Void
    ) {
        self.pdfURL = pdfURL
        self.anchors = anchors
        self.focusedAnchor = focusedAnchor
        self.pageJumpRequest = pageJumpRequest
        self.onSelectionChanged = onSelectionChanged
        self.onPageChanged = onPageChanged
    }

    public func makeCoordinator() -> ChambersPDFCoordinator {
        ChambersPDFCoordinator(
            onSelectionChanged: onSelectionChanged,
            onPageChanged: onPageChanged
        )
    }

    public func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        context.coordinator.attachObservers(to: view)
        if let doc = PDFDocument(url: pdfURL) {
            view.document = doc
            context.coordinator.loadedURL = pdfURL
        }
        return view
    }

    public func updateNSView(_ nsView: PDFView, context: Context) {
        if context.coordinator.loadedURL != pdfURL {
            nsView.document = PDFDocument(url: pdfURL)
            context.coordinator.loadedURL = pdfURL
            context.coordinator.lastRenderedAnchorSignature = []
        }
        context.coordinator.syncHighlights(anchors: anchors, focusedAnchorID: focusedAnchor?.id)
        context.coordinator.jumpIfNeeded(to: focusedAnchor)
        context.coordinator.jumpIfNeeded(to: pageJumpRequest)
    }
}
#endif
#endif
