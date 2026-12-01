import CoreGraphics
import CoreText
import Foundation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Pure CoreGraphics Selectable-Text Opinion PDF Renderer
// Converts pulled public-reporter opinions into read-only, selectable-text PDFs
// so Case Desk PDFView, quote pinning, Apple Pencil margins, and page-indexed
// verification work identically offline on iPhone, iPad, and Mac.

public enum OpinionPDFRenderer {
    public static func renderPDF(from opinion: CourtListenerOpinionDocument) throws -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter

        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "OpinionPDFRenderer", code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not initialize PDF context."])
        }

        let attributed = buildAttributedDocument(from: opinion)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)

        let marginX: CGFloat = 54
        let topMargin: CGFloat = 54
        let bottomMargin: CGFloat = 54
        let contentRect = CGRect(
            x: marginX,
            y: bottomMargin + 18,
            width: mediaBox.width - (marginX * 2),
            height: mediaBox.height - topMargin - bottomMargin - 18
        )

        var currentRange = CFRange(location: 0, length: 0)
        var pageNumber = 1

        repeat {
            ctx.beginPDFPage(nil)
            let path = CGMutablePath()
            path.addRect(contentRect)

            let frame = CTFramesetterCreateFrame(framesetter, currentRange, path, nil)
            CTFrameDraw(frame, ctx)

            drawPageFooter(
                in: ctx,
                pageNumber: pageNumber,
                title: opinion.caseName,
                mediaBox: mediaBox,
                marginX: marginX
            )

            ctx.endPDFPage()

            let visibleRange = CTFrameGetVisibleStringRange(frame)
            let nextLocation = visibleRange.location + visibleRange.length
            if nextLocation <= currentRange.location || nextLocation >= attributed.length {
                break
            }
            currentRange = CFRange(location: nextLocation, length: 0)
            pageNumber += 1
        } while currentRange.location < attributed.length && pageNumber <= 250

        ctx.closePDF()
        return data as Data
    }

    private static func buildAttributedDocument(from opinion: CourtListenerOpinionDocument) -> NSAttributedString {
        let result = NSMutableAttributedString()

        let titleFont = CTFontCreateWithName("Baskerville-Bold" as CFString, 18, nil)
        let metaFont = CTFontCreateWithName("HelveticaNeue" as CFString, 10, nil)
        let headingFont = CTFontCreateWithName("Baskerville-SemiBold" as CFString, 13, nil)
        let bodyFont = CTFontCreateWithName("Georgia" as CFString, 11, nil)

        var titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: CGColor(gray: 0.08, alpha: 1.0),
        ]
        var metaAttrs: [NSAttributedString.Key: Any] = [
            .font: metaFont,
            .foregroundColor: CGColor(gray: 0.30, alpha: 1.0),
        ]
        var headingAttrs: [NSAttributedString.Key: Any] = [
            .font: headingFont,
            .foregroundColor: CGColor(gray: 0.12, alpha: 1.0),
        ]
        var bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: CGColor(gray: 0.10, alpha: 1.0),
        ]
        #if canImport(UIKit) || canImport(AppKit)
        let bodyParagraph = NSMutableParagraphStyle()
        bodyParagraph.lineSpacing = 4
        bodyParagraph.paragraphSpacing = 8

        let metaParagraph = NSMutableParagraphStyle()
        metaParagraph.lineSpacing = 2.5
        metaParagraph.paragraphSpacing = 4

        titleAttrs[.paragraphStyle] = metaParagraph
        metaAttrs[.paragraphStyle] = metaParagraph
        headingAttrs[.paragraphStyle] = metaParagraph
        bodyAttrs[.paragraphStyle] = bodyParagraph
        #endif

        result.append(NSAttributedString(string: "\(opinion.caseName)\n", attributes: titleAttrs))

        var metaLines: [String] = []
        if !opinion.citation.isEmpty { metaLines.append("Citation: \(opinion.citation)") }
        if !opinion.court.isEmpty { metaLines.append("Court: \(opinion.court)") }
        if !opinion.decisionDate.isEmpty { metaLines.append("Decision Date: \(opinion.decisionDate)") }
        if !opinion.judges.isEmpty { metaLines.append("Judges: \(opinion.judges)") }
        if !opinion.sourceURL.isEmpty { metaLines.append("Source: \(opinion.sourceURL)") }
        metaLines.append("Notice: \(opinion.attributionNotice)")

        result.append(NSAttributedString(string: metaLines.joined(separator: "\n") + "\n\n", attributes: metaAttrs))

        for section in opinion.sections {
            let header = section.author.isEmpty
                ? "\(section.roleLabel) Opinion\n"
                : "\(section.roleLabel) Opinion (\(section.author))\n"
            result.append(NSAttributedString(string: header, attributes: headingAttrs))
            result.append(NSAttributedString(string: "\(section.text)\n\n", attributes: bodyAttrs))
        }

        return result
    }

    private static func drawPageFooter(
        in ctx: CGContext,
        pageNumber: Int,
        title: String,
        mediaBox: CGRect,
        marginX: CGFloat
    ) {
        let footerFont = CTFontCreateWithName("HelveticaNeue" as CFString, 9, nil)
        let truncatedTitle = title.count > 64 ? String(title.prefix(61)) + "..." : title
        let footerString = "\(truncatedTitle)   ·   Page \(pageNumber)"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: footerFont,
            .foregroundColor: CGColor(gray: 0.45, alpha: 1.0),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: footerString, attributes: attrs))
        ctx.textPosition = CGPoint(x: marginX, y: 30)
        CTLineDraw(line, ctx)
    }
}
